# Windows build and validation

Use PowerShell and Zig **0.15.2**. The official Windows x64 compiler archive has SHA-256 `3a0ed1e8799a2f8ce2a6e6290a9ff22e6906f8227865911fb7ddedc3cc14cb0c`. Zig includes its linker, target libraries and resource compiler. All plugin sources and headers are vendored. [Zig download](https://ziglang.org/download/0.15.2/zig-x86_64-windows-0.15.2.zip)

Choose `x64` (default), `x86` or `arm64`. The plugin and both test executables target the selected architecture. Supply an official portable host of the same architecture, version 8.9.9.1 or later. Keep its XML models alongside the executable.

```powershell
$arch = 'x86'
$zig = (Resolve-Path '.tools/zig-x86_64-windows-0.15.2/zig.exe').Path
$npp = (Resolve-Path '.tools/npp-x86/notepad++.exe').Path
.\build.ps1 -Zig $zig -Architecture $arch -Tests
.\tests\pe.ps1 -Architecture $arch
.\release.ps1 -Zig $zig -Architecture $arch -NotepadExe $npp
.\tests\distribution.ps1 -Architecture $arch
```

The x64 build writes to `build/`. Other targets write to `build/<architecture>/`. Packaging writes separate manifests and deterministic ZIPs to `dist/1.1.2/<architecture>/`. Existing, different output is rejected. To prepare a cross-compiled candidate without running it, pass `-PackageOnly` to the release script. This performs the PE and ZIP checks and skips runtime validation. For reproducibility run packaging twice with identical sources, Zig and PowerShell/.NET versions and compare both manifest entries.

## Native ARM64 validation

Use a Windows ARM64 machine or a GitHub Actions `windows-11-arm` runner. Copy the candidate ZIP, manifest, repository and a portable **ARM64** Notepad++ there. The x64 Windows Zig distribution can run under Windows emulation to build the ARM64 test programs. Run the following in a fresh checkout. The tests start their own portable host on an isolated desktop.

```powershell
$arch = 'arm64'
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'Arm64') { throw 'Native ARM64 Windows required.' }
.\build.ps1 -Architecture $arch -Zig $zig -Tests
Expand-Archive -LiteralPath $zip -DestinationPath build/arm64-packed
$dll = 'build/arm64-packed/DocxReader.dll'
# Compare the ZIP and extracted DLL hashes with the candidate manifest.
Get-FileHash -LiteralPath $zip,$dll
.\tests\pe.ps1 -Architecture $arch -Dll $dll
.\tests\run.ps1 -Architecture $arch -NotepadExe $npp -Dll $dll -Mode light
.\tests\run.ps1 -Architecture $arch -NotepadExe $npp -Dll $dll -Mode dark
```

Set `$zip`, `$zig` and `$npp` to the files on that machine. Record the hashes, host version and exit status. Repeat the Plugins Admin install, update (when a previous compatible package exists) and remove sequence with matching debug host and updater. The 1.1.2 ARM64 build passed native parser, UBSan, portable host, large export and Plugins Admin tests. [GitHub runner specifications](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
