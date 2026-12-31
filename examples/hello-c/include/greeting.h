#ifndef GREETING_H
#define GREETING_H

#include <stddef.h>

/* Writes a greeting for name and returns its length, as snprintf does. */
int greeting(char *text, size_t size, const char *name);

#endif
