//! Terminal SSH interaktif native (PTY + shell) lewat russh.
//!
//! macOS & Windows menjalankan `ssh` milik sistem; iOS tidak punya, jadi app iOS memakai ini.
//! Alur: `SshShell::open` → loop `read()` sampai `None` → `write()` untuk ketikan, `resize()` saat ukuran berubah.

use std::sync::Arc;

use russh::client::{self, Handle};
use russh::{ChannelMsg, ChannelReadHalf, ChannelWriteHalf, Disconnect};
use tokio::sync::Mutex;

use crate::model::EnvVar;
use crate::ssh::{self, Client, SshTarget};
use crate::CoreError;

#[derive(uniffi::Object)]
pub struct SshShell {
    handle: Mutex<Option<Handle<Client>>>,
    /// Koneksi jump host (jika lewat ProxyJump), ditutup bersama sesi.
    jump: Mutex<Option<Handle<Client>>>,
    write: ChannelWriteHalf<client::Msg>,
    read: Mutex<ChannelReadHalf>,
    exit: std::sync::Mutex<Option<u32>>,
}

fn err(e: impl std::fmt::Display) -> CoreError {
    CoreError::Ssh { msg: e.to_string() }
}

#[uniffi::export(async_runtime = "tokio")]
impl SshShell {
    /// Buka koneksi SSH, minta PTY `xterm-256color` berukuran `cols`×`rows`, lalu jalankan shell login.
    #[uniffi::constructor]
    pub async fn open(target: SshTarget, cols: u32, rows: u32, env: Vec<EnvVar>) -> Result<Arc<Self>, CoreError> {
        Self::open_via(None, target, cols, rows, env).await
    }

    /// Sama dengan `open`, lewat jump host jika `jump` diisi.
    #[uniffi::constructor]
    pub async fn open_via(jump: Option<SshTarget>, target: SshTarget, cols: u32, rows: u32, env: Vec<EnvVar>) -> Result<Arc<Self>, CoreError> {
        let (handle, jump) = ssh::connect_via(jump.as_ref(), &target).await?;
        let channel = handle.channel_open_session().await.map_err(err)?;
        for e in env.into_iter().filter(|e| !e.name.is_empty()) {
            // Server sering menolak SetEnv (AcceptEnv); bukan alasan untuk gagal
            let _ = channel.set_env(false, e.name, e.value).await;
        }
        channel
            .request_pty(true, "xterm-256color", cols.max(1), rows.max(1), 0, 0, &[])
            .await
            .map_err(err)?;
        channel.request_shell(true).await.map_err(err)?;
        let (read, write) = channel.split();
        Ok(Arc::new(Self {
            handle: Mutex::new(Some(handle)),
            jump: Mutex::new(jump),
            write,
            read: Mutex::new(read),
            exit: std::sync::Mutex::new(None),
        }))
    }

    /// Keluaran berikutnya dari server (stdout + stderr). `None` = sesi sudah berakhir.
    pub async fn read(&self) -> Option<Vec<u8>> {
        let mut r = self.read.lock().await;
        loop {
            match r.wait().await? {
                ChannelMsg::Data { data } => return Some(data.to_vec()),
                ChannelMsg::ExtendedData { data, .. } => return Some(data.to_vec()),
                ChannelMsg::ExitStatus { exit_status } => *self.exit.lock().unwrap() = Some(exit_status),
                ChannelMsg::Close => return None,
                _ => {}
            }
        }
    }

    /// Kirim ketikan / tempelan ke shell.
    pub async fn write(&self, data: Vec<u8>) -> Result<(), CoreError> {
        self.write.data_bytes(data).await.map_err(err)
    }

    /// Beri tahu server ukuran terminal baru.
    pub async fn resize(&self, cols: u32, rows: u32) {
        let _ = self.write.window_change(cols.max(1), rows.max(1), 0, 0).await;
    }

    /// Kode keluar shell, jika server mengirimnya.
    pub fn exit_status(&self) -> Option<u32> {
        *self.exit.lock().unwrap()
    }

    /// Tutup channel dan koneksi.
    pub async fn close(&self) {
        let _ = self.write.close().await;
        if let Some(h) = self.handle.lock().await.take() {
            let _ = h.disconnect(Disconnect::ByApplication, "", "en").await;
        }
        if let Some(j) = self.jump.lock().await.take() {
            let _ = j.disconnect(Disconnect::ByApplication, "", "en").await;
        }
    }
}
