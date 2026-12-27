//! A browser with a working title: Chromium through Qt WebEngine, our own interface in ui/, the rest in Rust.
//!
//! Run: `browser [--private] [address]`.

mod address;
mod agent;
mod ai;
mod blocker;
mod bring;
mod filters;
mod spelling;
mod store;
mod vault;
mod widevine;
mod worker;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

/// The working title. Change it here, in Cargo.toml and in packaging/ once there is a real name.
pub const NAME: &str = "browser";

fn main() {
    // a private window is a program of its own: it shares nothing with the normal one
    if !store::private() {
        if store::hand_over(&store::wanted(), 100) {
            return;
        }
        store::forget();
    }
    store::prepare();
    blocker::qobject::start_webengine();
    let mut app = QGuiApplication::new();
    app.pin_mut().set_application_name(&QString::from(NAME));
    QGuiApplication::set_desktop_file_name(&QString::from(NAME));

    let mut engine = QQmlApplicationEngine::new();
    engine.pin_mut().on_object_creation_failed(|_, _| std::process::exit(1)).release();
    engine.pin_mut().load(&QUrl::from("qrc:/qt/qml/browser/Main.qml"));
    let code = app.pin_mut().exec();
    drop(engine); // the pages go before the application
    store::settled();
    vault::settled();
    std::process::exit(code);
}
