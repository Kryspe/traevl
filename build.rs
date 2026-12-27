use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    let mut files = vec![
        QmlFile::from("Main.qml"),
        QmlFile::from("ui/Cfg.qml").singleton(true),
        QmlFile::from("ui/Lib.qml").singleton(true),
    ];
    for entry in std::fs::read_dir("ui").unwrap() {
        let path = entry.unwrap().path();
        if path.extension().is_some_and(|e| e == "qml") && !path.ends_with("Cfg.qml") && !path.ends_with("Lib.qml") {
            files.push(QmlFile::from(path));
        }
    }
    println!("cargo::rerun-if-changed=ui");
    CxxQtBuilder::new_qml_module(QmlModule::new("browser").qml_files(files))
        .qt_module("WebEngineCore")
        .qt_module("WebEngineQuick")
        .qrc_resources(["assets/icons.ttf", "assets/SourceSans3.ttf"])
        .files(["src/agent.rs", "src/ai.rs", "src/blocker.rs", "src/store.rs", "src/vault.rs", "src/worker.rs"])
        .build();
}
