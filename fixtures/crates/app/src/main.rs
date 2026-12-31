fn main() {
    println!("{} Your score is {}.", greeting::hello("Sangulum"), score::total(&[19, 23]));
}

#[cfg(test)]
mod tests {
    #[test]
    fn uses_the_vendored_package() {
        assert_eq!(greeting::hello("Rust"), "Hello, Rust!");
    }
}
