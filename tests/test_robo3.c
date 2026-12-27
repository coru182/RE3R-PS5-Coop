/* Lee por stdin: direccion bytes(64 hex); escribe largo y copia lejana, para compararlos con capstone. */
#include <stdio.h>
#include <string.h>
#include "robo.h"
int main(void) {
    unsigned long long a; char h[80];
    while (scanf("%llx %79s", &a, h) == 2) {
        uint8_t c[32], o[112] = {0};
        for (int i = 0; i < 32; i++) { unsigned b; sscanf(h + 2 * i, "%2x", &b); c[i] = (uint8_t)b; }
        int n = steal_far(c, a, o, sizeof o);
        printf("%llx %d ", a, n); for (int i = 0; i < n; i++) printf("%02x", o[i]); puts(n ? "" : "-");
    }
}
