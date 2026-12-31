package main

/*
#include <sqlite3.h>
#include "include/name.h"
*/
import "C"

import (
	_ "embed"
	"fmt"
	"strings"
)

//go:embed message.txt
var message string

func version() string {
	return C.GoString(C.sqlite3_libversion())
}

func main() {
	fmt.Println(strings.TrimSpace(message), C.LIBRARY_NAME, version())
}
