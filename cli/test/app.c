// What cli/test.sh boots: files, a socket, floating point, entropy, the date
// and the exit status.
#include <arpa/inet.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static int fail(const char *what) {
    perror(what);
    return 1;
}

int main(int argc, char **argv) {
    if (argc > 1 && strcmp(argv[1], "crash") == 0)
        return *(volatile int *)8;

    char text[64] = "";
    FILE *file = fopen("/etc/greeting", "r");
    if (!file || !fgets(text, sizeof text, file))
        return fail("/etc/greeting");
    fclose(file);
    printf("greeting: %s", text);

    long double number = strtold("1.25", NULL) * 3;
    printf("number: %.3Lf %.3f %d\n", number, (double)number / 2, (int)number);

    unsigned long random = 0;
    if (getrandom(&random, sizeof random, 0) != sizeof random || random == 0)
        return fail("getrandom");
    if (time(NULL) < 1700000000)
        return fail("time");

    int listener = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in address = {.sin_family = AF_INET, .sin_port = htons(7)};
    if (listener < 0 || bind(listener, (struct sockaddr *)&address, sizeof address) || listen(listener, 1))
        return fail("listen");
    // Without a newline: the console must pass it on as it is.
    printf("listening> ");
    fflush(stdout);
    int peer = accept(listener, NULL, NULL);
    ssize_t count = peer < 0 ? -1 : read(peer, text, sizeof text);
    if (count <= 0 || write(peer, text, count) != count)
        return fail("echo");
    close(peer);

    const char *status = getenv("STATUS");
    return status ? atoi(status) : 0;
}
