package app;

public final class Main {
    public static void main(String[] words) {
        System.out.println(Greeting.of(words.length == 0 ? "world" : words[0]));
    }
}
