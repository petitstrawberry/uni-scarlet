# The kernel's Linux entries in C

- `scarlet_unikernel_linux.h` declares the entries the kernel generates from its
  system call table. The musl build reads it too.

The demo programs that call the entries directly (`entries.c`, and the
no-libc `hello.c`) live in the hello projects' `bsp/app/`.
