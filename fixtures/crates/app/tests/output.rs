use std::process::Command;

#[test]
fn prints_the_score() {
    let output = Command::new(env!("CARGO_BIN_EXE_hello")).output().unwrap();
    assert_eq!(String::from_utf8(output.stdout).unwrap(), "Hello, Sangulum! Your score is 42.\n");
}

#[test]
fn runs_in_the_package() {
    assert!(std::path::Path::new("tests/output.rs").exists());
}
