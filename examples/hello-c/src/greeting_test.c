#include <assert.h>
#include <string.h>

#include "greeting.h"

int main(void) {
    char text[16];
    assert(greeting(text, sizeof text, "C") == 9);
    assert(strcmp(text, "Hello, C!") == 0);
    return 0;
}
