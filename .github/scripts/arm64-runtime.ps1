param([switch]$Lifecycle)
$ErrorActionPreference = 'Stop'
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'Arm64' -or
    $env:RUNNER_ARCH -ne 'ARM64') { throw 'Native ARM64 Windows runner required.' }
$inputs = (Resolve-Path 'build/ci-inputs').Path
$work = (New-Item -ItemType Directory -Force 'build/native-validation').FullName
$scripts = $PSScriptRoot
$zig = "$inputs/zig/zig-aarch64-windows-0.15.2/zig.exe"
$hostDir = "$inputs/portable"
$npp = "$hostDir/notepad++.exe"
$package = 'DocxReader-1.1.2-arm64-plugins-admin.zip'
$zipHash = 'c6c72bf92ec21818d12132a807e7ff20f7317e918018d16edcddf9a915643f0d'
$dllHash = 'df41d86dc3efd2b98e0fc90ec7eefffec88565e616ba3fbf2b2905ab5d213f81'
function Assert-Arm64($file) {
    $b = [IO.File]::ReadAllBytes((Resolve-Path $file).Path)
    $pe = [BitConverter]::ToInt32($b,60)
    if ([BitConverter]::ToUInt32($b,$pe) -ne 0x4550 -or
        [BitConverter]::ToUInt16($b,$pe+4) -ne 0xaa64 -or
        [BitConverter]::ToUInt16($b,$pe+24) -ne 0x20b) { throw 'Expected native ARM64 PE32+.' }
}
function Assert-Digest($file,$expected) {
    if ((Get-FileHash -LiteralPath $file).Hash -ne $expected) { throw "Digest mismatch for $(Split-Path -Leaf $file)" }
}
$zip = "$inputs/$package"
$dll = "$work/DocxReader.dll"
if ($Lifecycle) {
    if (!(Test-Path -LiteralPath $zip)) { $zip = (Resolve-Path "dist/1.1.2/arm64/$package").Path }
    Assert-Digest $zip $zipHash
    Assert-Digest $dll $dllHash
    foreach ($exe in "$inputs/notepad-debug.exe","$inputs/gup-debug.exe") {
        Assert-Arm64 $exe
        $info = (Get-Item $exe).VersionInfo
        Write-Host "$(Split-Path -Leaf $exe) $($info.FileVersion) SHA-256 $((Get-FileHash $exe).Hash)"
    }
    # The first ARM64 release needs a lower-version DLL for the Updates tab.
    $seed = (New-Item -ItemType Directory "$work/seed").FullName
    foreach ($name in 'src','third_party','build.ps1') { Copy-Item -LiteralPath $name -Destination $seed -Recurse }
    $resource = "$seed/src/docxreader.rc"
    $rc = [IO.File]::ReadAllText($resource).Replace('1,1,2,0','1,1,1,0').Replace('1.1.2.0','1.1.1.0')
    [IO.File]::WriteAllText($resource,$rc)
    & "$seed/build.ps1" -Architecture arm64 -Zig $zig
    $old = "$seed/build/arm64/DocxReader.dll"
    Assert-Arm64 $old
    if ([version](Get-Item $old).VersionInfo.FileVersion -ne [version]'1.1.1.0') { throw 'Lower-version fixture missing.' }
    $entry = Get-Content -Raw "$scripts/pl.arm64.entry.json" | ConvertFrom-Json
    if ($entry.id -ne $zipHash -or $entry.version -ne '1.1.2.0') { throw 'ARM64 catalog identity mismatch.' }
    $catalog = "$work/pl.arm64.json"
    $list = Get-Content -Raw "$inputs/upstream-arm64.json" | ConvertFrom-Json
    if ($list.arch -ne 'arm64' -or 'DocxReader' -in $list.'npp-plugins'.'folder-name') { throw 'Unexpected catalog base.' }
    $all = [Collections.Generic.List[object]]::new()
    foreach ($row in $list.'npp-plugins') { $all.Add($row) }
    $index = 0
    while ($index -lt $all.Count -and [string]::CompareOrdinal($all[$index].'display-name'.ToLowerInvariant(), 'docxreader') -lt 0) { $index++ }
    $all.Insert($index, $entry)
    $list.'npp-plugins' = $all.ToArray()
    $list | ConvertTo-Json -Depth 6 | Set-Content -Encoding utf8 $catalog
    & python -B "$scripts/plugins_admin.py" --work $work --portable $hostDir --debug "$inputs/notepad-debug.exe" --updater "$inputs/gup-debug.exe" --seed $old --catalog $catalog --zip $zip
    if ($LASTEXITCODE) { throw 'Plugins Admin lifecycle failed.' }
    Assert-Digest $dll $dllHash
    Assert-Digest $zip $zipHash
    "PASS Plugins Admin install, update and remove after restart. ARM64 ZIP $zipHash. DLL $dllHash." | Add-Content $env:GITHUB_STEP_SUMMARY
    return
}
foreach ($exe in $zig,$npp) { Assert-Arm64 $exe }
$signature = Get-AuthenticodeSignature -LiteralPath $npp
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'NOTEPAD++' -or
    [version](Get-Item $npp).VersionInfo.FileVersion -ne [version]'8.9.9.1') { throw 'Portable host identity mismatch.' }
Write-Host "OS $([Environment]::OSVersion.Version); runner $env:ImageVersion; source $env:GITHUB_SHA"
Write-Host "Portable Notepad++ $((Get-Item $npp).VersionInfo.FileVersion) SHA-256 $((Get-FileHash $npp).Hash)"
& ./build.ps1 -Architecture arm64 -Zig $zig -Tests
foreach ($file in 'parser-tests.exe','notepad-tests.exe','DocxReader.dll') { Assert-Arm64 "build/arm64/$file" }
Assert-Digest 'build/arm64/DocxReader.dll' $dllHash
if (!(Test-Path -LiteralPath $zip)) {
    & ./release.ps1 -Architecture arm64 -Zig $zig -PackageOnly
    & ./tests/distribution.ps1 -Architecture arm64
    $zip = (Resolve-Path "dist/1.1.2/arm64/$package").Path
}
Assert-Digest $zip $zipHash
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $members = @($archive.Entries | Where-Object FullName -ceq 'DocxReader.dll')
    if ($members.Count -ne 1 -or $archive.Entries.Count -ne 20) { throw 'Unexpected release contents.' }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($members[0], $dll)
} finally { $archive.Dispose() }
Assert-Digest $dll $dllHash
& ./tests/pe.ps1 -Architecture arm64 -Dll $dll
foreach ($mode in 'baseline','light','dark','light') {
    $start = [Diagnostics.Stopwatch]::StartNew()
    & ./tests/run.ps1 -Architecture arm64 -NotepadExe $npp -Dll $dll -Mode $mode
    Write-Host "PASS $mode $([math]::Round($start.Elapsed.TotalSeconds,1)) seconds"
}
$env:ZIG_GLOBAL_CACHE_DIR = (Resolve-Path build/zig-global).Path
$env:ZIG_LOCAL_CACHE_DIR = (Resolve-Path build/zig-local).Path
$packedProbe = "$work/packaged.exe"
& $zig c++ -target aarch64-windows-gnu -std=c++20 -fexperimental-library -Os -municode -DUNICODE -D_UNICODE -DNOMINMAX -DWIN32_LEAN_AND_MEAN -Ithird_party/npp "$scripts/packaged.cpp" -luser32 -lshell32 -lole32 -lcomctl32 -liphlpapi -o $packedProbe
if ($LASTEXITCODE) { throw 'Packaged-DLL test driver did not build.' }
Assert-Arm64 $packedProbe
& ./tests/fixtures.ps1 -Directory "$work/fixtures"
& python -B "$scripts/large_preview.py" $packedProbe "$work/fixtures/simple.docx" $hostDir $dll "$work/large"
if ($LASTEXITCODE) { throw 'Large document fidelity check failed.' }

& ./build.ps1 -Architecture arm64 -Zig $zig -UndefinedChecks
& ./tests/run.ps1 -Architecture arm64
Assert-Digest $dll $dllHash
Assert-Digest $zip $zipHash
"Core ARM64 tests passed on $env:ImageVersion at $env:GITHUB_SHA. ZIP $zipHash. DLL $dllHash. Native parser, UBSan, portable host and large exports passed. Lifecycle follows separately." | Add-Content $env:GITHUB_STEP_SUMMARY

