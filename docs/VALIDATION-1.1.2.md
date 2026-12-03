# Windows validation for 1.1.2

| Target | Build and package | Runtime coverage |
| --- | --- | --- |
| Windows x64 | PE32+, AMD64 | Official portable Notepad++ 8.9.9.1 on Windows 11 x64 |
| Windows x86 | PE32, I386 | Official portable Notepad++ 8.9.9.1 under WOW64 on Windows 11 x64 |
| Windows ARM64 | PE32+, ARM64 | Native execution pending |

Two clean builds per target produced identical DLL and ZIP hashes. The package checks covered the DLL at the ZIP root, version 1.1.2.0, all six undecorated exports, system imports, component notices, relocations, NX, ASLR and the architecture-specific CFG load configuration. High-entropy VA was present on x64 and ARM64.

The x86 and x64 tests used DLLs extracted from the candidate ZIPs. Light and dark portable-host tests exercised preview creation, export, read-only protection and shutdown. The light-mode tests also covered dialog-based opening, drag and drop, session restoration and recovery. The source documents retained their original hashes. The native parser suite included 128 generated cases. The desktop Microsoft Word producer and private clipboard-station test were unavailable.

On each of x86 and x64, Plugins Admin installed the candidate, updated a lower version and removed the plugin. The restarted hosts showed the expected catalog state and installed DLL digest. A loopback server supplied the exact candidate ZIP. The x64 update started from the published 1.1.1 DLL. The x86 update started from a local lower-version fixture because this is the first Win32 package.

The ARM64 test procedure uses a native Windows ARM64 host, the exact candidate ZIP and a portable ARM64 edition of Notepad++. [Build and test commands](../BUILD.md)
