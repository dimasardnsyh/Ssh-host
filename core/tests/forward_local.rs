//! Jump host & port forwarding native ke sshd lokal. Butuh DJIE_TEST_PORT + DJIE_TEST_KEY (lihat scripts/test-sftp.sh).
//! sshd yang sama dipakai sebagai jump host sekaligus tujuan.
use djie_core::{LocalForward, SftpClient, SshShell, SshTarget};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

fn target() -> Option<SshTarget> {
    let port = std::env::var("DJIE_TEST_PORT").ok()?.parse().ok()?;
    let key = std::fs::read_to_string(std::env::var("DJIE_TEST_KEY").ok()?).ok()?;
    Some(SshTarget {
        hostname: "127.0.0.1".into(), port, username: std::env::var("USER").unwrap_or_default(),
        password: None, private_key: Some(key), passphrase: None, use_agent: false, proxy: None,
    })
}

#[tokio::test]
async fn shell_and_sftp_via_jump_host() {
    let Some(t) = target() else { eprintln!("dilewati: DJIE_TEST_PORT/DJIE_TEST_KEY tidak diset"); return };
    // Tujuan dicapai dari sisi jump host sebagai "localhost"
    let mut inner = t.clone();
    inner.hostname = "localhost".into();
    let sh = SshShell::open_via(Some(t.clone()), inner.clone(), 80, 24, vec![]).await.unwrap();
    sh.write(b"echo lewat-$((1+1))-jump; exit 0\n".to_vec()).await.unwrap();
    let mut out = String::new();
    while let Some(c) = tokio::time::timeout(std::time::Duration::from_secs(10), sh.read()).await.expect("timeout") {
        out.push_str(&String::from_utf8_lossy(&c));
    }
    assert!(out.contains("lewat-2-jump"), "{out}");
    sh.close().await;

    let sftp = SftpClient::connect_via(Some(t), inner).await.unwrap();
    assert!(!sftp.home().await.unwrap().is_empty());
    sftp.close().await;
}

#[tokio::test]
async fn local_forward_to_echo_server() {
    let Some(t) = target() else { eprintln!("dilewati: DJIE_TEST_PORT/DJIE_TEST_KEY tidak diset"); return };
    // Server echo TCP di Mac ini sebagai tujuan forwarding
    let echo = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let echo_port = echo.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((mut s, _)) = echo.accept().await {
            tokio::spawn(async move {
                let (mut r, mut w) = s.split();
                let _ = tokio::io::copy(&mut r, &mut w).await;
            });
        }
    });

    // Langsung dan lewat jump host
    for jump in [None, Some(t.clone())] {
        let mut dest = t.clone();
        if jump.is_some() { dest.hostname = "localhost".into(); }
        let fwd = LocalForward::start(jump, dest, "127.0.0.1".into(), 0, "127.0.0.1".into(), echo_port).await.unwrap();
        assert!(fwd.is_alive());
        let mut c = tokio::net::TcpStream::connect(("127.0.0.1", fwd.port())).await.unwrap();
        c.write_all(b"halo djie").await.unwrap();
        let mut buf = [0u8; 9];
        tokio::time::timeout(std::time::Duration::from_secs(10), c.read_exact(&mut buf)).await.expect("timeout").unwrap();
        assert_eq!(&buf, b"halo djie");
        assert_eq!(fwd.total_connections(), 1);
        drop(c);
        fwd.stop().await;
        assert!(!fwd.is_alive());
    }

    // Port yang sudah dipakai → error jelas
    let busy = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let p = busy.local_addr().unwrap().port();
    assert!(LocalForward::start(None, t, "127.0.0.1".into(), p, "127.0.0.1".into(), echo_port).await.is_err());
}
