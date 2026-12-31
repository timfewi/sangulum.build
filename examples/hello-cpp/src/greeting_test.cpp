#include "greeting.hpp"

#include <iostream>

int main() {
    if (greeting("C++") == "Hello, C++!") return 0;
    std::cerr << "unexpected greeting: " << greeting("C++") << "\n";
    return 1;
}
