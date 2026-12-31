use std::process::Command;

#[test]
fn prints_the_greeting() {
    let output = Command::new(env!("CARGO_BIN_EXE_hello")).output().unwrap();
    assert!(output.status.success());
    assert_eq!(output.stdout, b"Hello, Sangulum!\n");
}
