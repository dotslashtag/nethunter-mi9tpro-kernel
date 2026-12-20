# Security

## Known trade-offs

This kernel is for a dedicated lab phone. These are deliberate, so please don't report them:

- `CFI_CLANG`, `SHADOW_CALL_STACK` and `VMAP_STACK` are off
  ([why](docs/TROUBLESHOOTING.md#the-injection-panic)).
- The phone needs an unlocked bootloader and root.

## Reporting a problem

Please report problems in this repo's own files privately, for example a script that could leak
the signing key or run something unsafe as root:

- Use **Report a vulnerability** in this repo's **Security** tab if it's available, or
- Contact me through [dotslashtag.online](https://dotslashtag.online/#contact).

Report bugs in the kernel, drivers, AnyKernel3 or Magisk to those projects.

## If you leak your signing key

Anyone with `kernel/out/certs/signing_key.pem` can sign modules your kernel will trust. Delete
`kernel/out`, rebuild, and flash both new zips. The new build gets a new key.
