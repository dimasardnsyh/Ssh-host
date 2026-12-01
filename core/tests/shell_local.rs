//! Tes `SshShell` (terminal interaktif) ke sshd lokal. Butuh DJIE_TEST_PORT + DJIE_TEST_KEY (lihat scripts/test-sftp.sh).
use djie_core::{EnvVar, SshShell, SshTarget};

fn target() -> Option<SshTarget> {
    let port = std::env::var("DJIE_TEST_PORT").ok()?.parse().ok()?;
    let key = std::fs::read_to_string(std::env::var("DJIE_TEST_KEY").ok()?).ok()?;
    Some(SshTarget {
        hostname: "127.0.0.1".into(), port, username: std::env::var("USER").unwrap_or_default(),
        password: None, private_key: Some(key), passphrase: None, use_agent: false, proxy: None,
    })
}

#[tokio::test]
async fn interactive_shell() {
    let Some(t) = target() else { eprintln!("dilewati: DJIE_TEST_PORT/DJIE_TEST_KEY tidak diset"); return };
    let sh = SshShell::open(t, 100, 30, vec![EnvVar { name: "LANG".into(), value: "en_US.UTF-8".into() }]).await.unwrap();
    sh.resize(120, 40).await;
    sh.write(b"stty size; echo djie-$((40+2)); exit 7\n".to_vec()).await.unwrap();
    let mut out = String::new();
    while let Some(chunk) = tokio::time::timeout(std::time::Duration::from_secs(10), sh.read()).await.expect("timeout") {
        out.push_str(&String::from_utf8_lossy(&chunk));
    }
    assert!(out.contains("40 120"), "ukuran PTY tidak berubah: {out}");
    assert!(out.contains("djie-42"), "{out}");
    assert_eq!(sh.exit_status(), Some(7));
    sh.close().await;
}
