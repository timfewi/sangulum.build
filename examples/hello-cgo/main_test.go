package main

import (
	"strings"
	"testing"
)

func TestSQLite(t *testing.T) {
	if got := version(); !strings.HasPrefix(got, "3.") {
		t.Fatalf("unexpected SQLite version %q", got)
	}
}
