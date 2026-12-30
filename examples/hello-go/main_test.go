package main

import "testing"

func TestGreeting(t *testing.T) {
	if got := greeting("Go"); got != "Hello, Go!" {
		t.Fatalf("unexpected greeting %q", got)
	}
}
