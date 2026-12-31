fn main() {
    println!("{}", score::total(&[1, 2]));
}

#[test]
fn adds_two_points() {
    assert_eq!(score::total(&[1, 2]), 3);
}
