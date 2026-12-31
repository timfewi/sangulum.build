package calc

import "testing"

func TestDouble(t *testing.T) {
	if Double(21) != 42 {
		t.Fatal("expected 42")
	}
}
