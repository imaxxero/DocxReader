# Windows validation for 1.1.2

| Target | Build and package | Runtime coverage |
| --- | --- | --- |
| Windows x64 | PE32+, AMD64 | Official portable Notepad++ 8.9.9.1 on Windows 11 x64 |
| Windows x86 | PE32, I386 | Official portable Notepad++ 8.9.9.1 under WOW64 on Windows 11 x64 |
| Windows ARM64 | PE32+, ARM64 | Native Windows ARM64 CI passed |

Two clean builds per target produced identical DLL and ZIP hashes. The package checks covered the DLL at the ZIP root, version 1.1.2.0, all six undecorated exports, system imports, component notices, relocations, NX, ASLR and the architecture-specific CFG load configuration. High-entropy VA was present on x64 and ARM64.

The x86 and x64 tests used DLLs extracted from the candidate ZIPs. Light and dark portable-host tests exercised preview creation, export, read-only protection and shutdown. The light-mode tests also covered dialog-based opening, drag and drop, session restoration and recovery. The source documents retained their original hashes. The native parser suite included 128 generated cases. The desktop Microsoft Word producer and private clipboard-station test were unavailable.

On each of x86 and x64, Plugins Admin installed the candidate, updated a lower version and removed the plugin. The restarted hosts showed the expected catalog state and installed DLL digest. A loopback server supplied the candidate ZIP used in that run. The subsequent gdtoa notice update changed one documentation member in each ZIP. All three extracted DLLs matched the tested binaries byte for byte. The x64 update started from the published 1.1.1 DLL. The x86 update started from a local lower-version fixture because this is the first Win32 package.

The reported native Windows ARM64 run passed the parser, UBSan, portable host, large exports and Plugins Admin install, update and removal. The tested ARM64 ZIP SHA-256 is `09490dd0d47a626af08b57e19727b7ef1ca1a382036207da0d82c41409ca9130`. Its DLL SHA-256 is `df41d86dc3efd2b98e0fc90ec7eefffec88565e616ba3fbf2b2905ab5d213f81`. [Build and test commands](../BUILD.md)

The final ARM64 ZIP SHA-256 is `c6c72bf92ec21818d12132a807e7ff20f7317e918018d16edcddf9a915643f0d`. Compared with the tested ZIP above, only README.md, BUILD.md, CHANGELOG.md and docs/TESTING.md changed. The other 16 entries, including the DLL, are byte-for-byte identical. The x86 and x64 packages received the same four documentation updates.
