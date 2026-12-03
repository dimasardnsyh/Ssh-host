//! Tes start/stop/restart container di Docker lokal. Butuh container uji bernama DJIE_DOCKER_TEST_NAME
//! (mis. `docker run -d --name djie-test-uji redis:7-alpine`); tanpa itu dilewati.
use djie_core::DockerClient;

async fn state(c: &DockerClient, name: &str) -> String {
    let all = c.containers().await.expect("daftar container");
    all.into_iter().find(|x| x.name == name).map(|x| x.state).unwrap_or_default()
}

#[tokio::test]
async fn start_stop_restart() {
    let Ok(name) = std::env::var("DJIE_DOCKER_TEST_NAME") else { eprintln!("dilewati: DJIE_DOCKER_TEST_NAME tidak diset"); return };
    let c = DockerClient::local().expect("docker lokal");
    let id = c.containers().await.unwrap().into_iter().find(|x| x.name == name).expect("container uji ada").id;

    c.container_action(id.clone(), "stop".into()).await.expect("stop");
    assert_eq!(state(&c, &name).await, "exited");
    c.container_action(id.clone(), "start".into()).await.expect("start");
    assert_eq!(state(&c, &name).await, "running");
    c.container_action(id.clone(), "restart".into()).await.expect("restart");
    assert_eq!(state(&c, &name).await, "running");
}
