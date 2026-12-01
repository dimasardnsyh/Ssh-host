//! Port forwarding lokal (`ssh -L`) native lewat russh, untuk platform tanpa `ssh` sistem (iOS).
//!
//! Membuka listener di perangkat; setiap koneksi masuk diteruskan lewat channel `direct-tcpip`
//! ke `dest_host:dest_port` dari sisi server (bisa lewat jump host).

use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::sync::Arc;

use russh::client::Handle;
use tokio::net::TcpListener;
use tokio::sync::Mutex;
use tokio::task::JoinHandle;

use crate::ssh::{self, Client, SshTarget};
use crate::CoreError;

#[derive(uniffi::Object)]
pub struct LocalForward {
    handle: Arc<Handle<Client>>,
    jump: Mutex<Option<Handle<Client>>>,
    task: std::sync::Mutex<Option<JoinHandle<()>>>,
    port: u16,
    active: Arc<AtomicU32>,
    total: Arc<AtomicU32>,
    bytes: Arc<AtomicU64>,
    stopped: AtomicBool,
}

#[uniffi::export(async_runtime = "tokio")]
impl LocalForward {
    /// Sambungkan ke server (lewat `jump` jika diisi), lalu dengarkan di `bind_address:bind_port`
    /// (`bind_port` 0 = port acak). Gagal jika port sudah dipakai.
    #[uniffi::constructor]
    pub async fn start(
        jump: Option<SshTarget>,
        target: SshTarget,
        bind_address: String,
        bind_port: u16,
        dest_host: String,
        dest_port: u16,
    ) -> Result<Arc<Self>, CoreError> {
        let bind = if bind_address.trim().is_empty() { "127.0.0.1".to_string() } else { bind_address.trim().to_string() };
        let listener = TcpListener::bind((bind.as_str(), bind_port))
            .await
            .map_err(|e| CoreError::Ssh { msg: format!("port {bind}:{bind_port} tidak bisa dipakai: {e}") })?;
        let port = listener.local_addr()?.port();
        let (handle, jump) = ssh::connect_via(jump.as_ref(), &target).await?;
        let handle = Arc::new(handle);
        let (active, total, bytes) = (Arc::new(AtomicU32::new(0)), Arc::new(AtomicU32::new(0)), Arc::new(AtomicU64::new(0)));

        let h = handle.clone();
        let (a, t, b) = (active.clone(), total.clone(), bytes.clone());
        let task = tokio::spawn(async move {
            while let Ok((mut tcp, peer)) = listener.accept().await {
                let h = h.clone();
                let dest = dest_host.clone();
                let (a, t, b) = (a.clone(), t.clone(), b.clone());
                tokio::spawn(async move {
                    let Ok(ch) = h.channel_open_direct_tcpip(dest, dest_port as u32, peer.ip().to_string(), peer.port() as u32).await
                    else { return };
                    a.fetch_add(1, Ordering::SeqCst);
                    t.fetch_add(1, Ordering::SeqCst);
                    let mut stream = ch.into_stream();
                    if let Ok((up, down)) = tokio::io::copy_bidirectional(&mut tcp, &mut stream).await {
                        b.fetch_add(up + down, Ordering::SeqCst);
                    }
                    a.fetch_sub(1, Ordering::SeqCst);
                });
            }
        });

        Ok(Arc::new(Self {
            handle,
            jump: Mutex::new(jump),
            task: std::sync::Mutex::new(Some(task)),
            port,
            active,
            total,
            bytes,
            stopped: AtomicBool::new(false),
        }))
    }

    /// Port lokal yang benar-benar dipakai.
    pub fn port(&self) -> u16 {
        self.port
    }

    /// Koneksi yang sedang terbuka lewat tunnel.
    pub fn active_connections(&self) -> u32 {
        self.active.load(Ordering::SeqCst)
    }

    /// Jumlah koneksi sejak tunnel dibuka.
    pub fn total_connections(&self) -> u32 {
        self.total.load(Ordering::SeqCst)
    }

    /// Byte yang sudah lewat (dihitung saat koneksi selesai).
    pub fn bytes_transferred(&self) -> u64 {
        self.bytes.load(Ordering::SeqCst)
    }

    /// `false` jika koneksi SSH ke server sudah putus (mis. app lama di latar belakang).
    pub fn is_alive(&self) -> bool {
        !self.stopped.load(Ordering::SeqCst) && !self.handle.is_closed()
    }

    /// Tutup listener dan koneksi SSH.
    pub async fn stop(&self) {
        self.stopped.store(true, Ordering::SeqCst);
        if let Some(t) = self.task.lock().unwrap().take() {
            t.abort();
        }
        let _ = self.handle.disconnect(russh::Disconnect::ByApplication, "", "en").await;
        if let Some(j) = self.jump.lock().await.take() {
            let _ = j.disconnect(russh::Disconnect::ByApplication, "", "en").await;
        }
    }
}

impl Drop for LocalForward {
    fn drop(&mut self) {
        if let Some(t) = self.task.lock().unwrap().take() {
            t.abort();
        }
    }
}
