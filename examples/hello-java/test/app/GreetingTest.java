package app;

final class GreetingTest {
    public static void main(String[] words) {
        assert Greeting.of("Ada").equals("Hello, Ada!") : Greeting.of("Ada");
    }
}
