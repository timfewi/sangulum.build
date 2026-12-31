pub fn total(points: &[u32]) -> u32 {
    points.iter().sum()
}

#[cfg(test)]
mod tests {
    #[test]
    fn adds_all_points() {
        assert_eq!(super::total(&[1, 2, 3]), 6);
    }

    #[test]
    #[should_panic(expected = "overflow")]
    fn refuses_to_overflow() {
        super::total(&[u32::MAX, 1]);
    }
}
