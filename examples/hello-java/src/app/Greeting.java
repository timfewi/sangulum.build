package app;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;

final class Greeting {
    static String of(String name) {
        try (var text = Greeting.class.getResourceAsStream("greeting.txt")) {
            return new String(text.readAllBytes(), StandardCharsets.UTF_8).strip().formatted(name);
        } catch (IOException error) {
            throw new UncheckedIOException(error);
        }
    }
}
