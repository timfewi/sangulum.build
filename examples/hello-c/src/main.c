#include <stdio.h>

#include "greeting.h"

int main(void) {
    char text[32];
    greeting(text, sizeof text, "Sangulum");
    puts(text);
    return 0;
}
