# Tests

`tests/fixtures.ps1` and `tests/corpus.ps1` create synthetic packages from text and XML. `tests/parser.cpp` checks extraction, formatting options, rejected inputs and export behavior. The runner checks source hashes before and after each run.

`tests/notepad.cpp` drives an isolated Notepad++ instance. The light-mode run covers automatic opening, read-only state, reload, session restoration, clones and export dialogs. `tests/pe.ps1` checks each target machine, the file version, imports, expected plugin exports and mitigation flags. `tests/distribution.ps1` compares the packaged DLL with the release output and verifies the manifest.

The 1.1.1 release host was Windows 11 with Notepad++ 8.9.9.1 x64. Notepad++ 8.9.3 x64 was also exercised for backward compatibility. Version 1.1.2 was tested with portable Notepad++ 8.9.9.1 on x86, x64 and native Windows ARM64. The ARM64 run passed the parser, UBSan, portable host and large export checks. Plugins Admin installation, update and removal passed on all three architectures. [Run the tests](../BUILD.md)
