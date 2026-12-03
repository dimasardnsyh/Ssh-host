//! Server seperti Tailscale SSH: login diterima lewat metode "none" (identitas tailnet),
//! password & key tidak dipakai. Dashboard/SFTP/Info Server (SSH core) harus tetap bisa masuk.
use std::sync::Arc;

use djie_core::{run_remote, SshTarget};
use russh::server::{Auth, ChannelOpenHandle, Msg, Session};
use russh::{Channel, ChannelId, MethodKind, MethodSet};

struct TailscaleLike;

impl russh::server::Handler for TailscaleLike {
    type Error = russh::Error;

    async fn auth_none(&mut self, _user: &str) -> Result<Auth, Self::Error> {
        Ok(Auth::Accept)
    }

    async fn channel_open_session(&mut self, _channel: Channel<Msg>, reply: ChannelOpenHandle, _session: &mut Session) -> Result<(), Self::Error> {
        reply.accept().await;
        Ok(())
    }

    async fn exec_request(&mut self, channel: ChannelId, data: &[u8], session: &mut Session) -> Result<(), Self::Error> {
        session.channel_success(channel)?;
        session.data(channel, format!("ran: {}\n", String::from_utf8_lossy(data)).into_bytes())?;
        session.exit_status_request(channel, 0)?;
        session.eof(channel)?;
        session.close(channel)?;
        Ok(())
    }
}

#[tokio::test]
async fn login_with_none_auth_like_tailscale_ssh() {
    // known_hosts sementara, bukan milik pengguna
    let home = std::env::temp_dir().join(format!("djie-none-{}", std::process::id()));
    std::fs::create_dir_all(&home).unwrap();
    unsafe { std::env::set_var("HOME", &home) };

    let key = russh::keys::PrivateKey::from(russh::keys::ssh_key::private::Ed25519Keypair::from_seed(&[9u8; 32]));
    let config = Arc::new(russh::server::Config {
        keys: vec![key],
        methods: MethodSet::from(&[MethodKind::None][..]),
        auth_rejection_time: std::time::Duration::from_millis(10),
        ..Default::default()
    });
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((sock, _)) = listener.accept().await {
            let cfg = config.clone();
            tokio::spawn(async move {
                if let Ok(running) = russh::server::run_stream(cfg, sock, TailscaleLike).await {
                    let _ = running.await;
                }
            });
        }
    });

    // Tanpa password, key, maupun agent — persis host Tailscale SSH di Djie Shell
    let t = SshTarget {
        hostname: "127.0.0.1".into(),
        port,
        username: "root".into(),
        password: None,
        private_key: None,
        passphrase: None,
        use_agent: false,
        proxy: None,
    };
    let out = run_remote(t, "uptime".into(), 10).await.expect("login lewat metode none harus berhasil");
    assert_eq!(out.exit_code, Some(0));
    assert!(out.output.contains("ran: uptime"), "{}", out.output);

    // Dengan password tersimpan pun tetap masuk (none dicoba lebih dulu, seperti OpenSSH)
    let t2 = SshTarget {
        hostname: "127.0.0.1".into(),
        port,
        username: "root".into(),
        password: Some("tidak-dipakai".into()),
        private_key: None,
        passphrase: None,
        use_agent: false,
        proxy: None,
    };
    assert_eq!(run_remote(t2, "true".into(), 10).await.unwrap().exit_code, Some(0));
    std::fs::remove_dir_all(&home).ok();
}
