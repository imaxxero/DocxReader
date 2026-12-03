[CmdletBinding()]
param([ValidateSet('x64','x86','arm64')][string]$Architecture = 'x64',
      [string]$Dll)

$ErrorActionPreference = 'Stop'
if (!$Dll) {
    $bin = if ($Architecture -eq 'x64') { 'build' } else { "build/$Architecture" }
    $Dll = "$PSScriptRoot/../$bin/DocxReader.dll"
}
$name = (Get-Item -LiteralPath $Dll).FullName
$bytes = [IO.File]::ReadAllBytes($name)
$pe = [BitConverter]::ToInt32($bytes, 0x3c)
$opt = $pe + 24
$is32 = $Architecture -eq 'x86'
$machine = @{ x64=0x8664; x86=0x14c; arm64=0xaa64 }[$Architecture]
$magic = if ($is32) { 0x10b } else { 0x20b }
$dirs = $opt + $(if ($is32) { 96 } else { 112 })
$requiredFlags = if ($is32) { 0x0140 } else { 0x0160 }
if ([BitConverter]::ToUInt32($bytes, $pe) -ne 0x4550 -or
    [BitConverter]::ToUInt16($bytes, $pe + 4) -ne $machine -or
    [BitConverter]::ToUInt16($bytes, $opt) -ne $magic -or
    -not ([BitConverter]::ToUInt16($bytes, $pe + 22) -band 0x2000)) {
    throw "Incorrect PE format or machine for $Architecture."
}
$flags = [BitConverter]::ToUInt16($bytes, $opt + 70)
if (($flags -band $requiredFlags) -ne $requiredFlags) { throw 'Missing ASLR, high-entropy VA or NX compatibility.' }
$sections = $opt + [BitConverter]::ToUInt16($bytes, $pe + 20)
$count = [BitConverter]::ToUInt16($bytes, $pe + 6)

function To-Offset([uint32]$Address) {
    for ($section = $sections; $section -lt $sections + 40 * $count; $section += 40) {
        $start = [BitConverter]::ToUInt32($bytes, $section + 12)
        $size = [BitConverter]::ToUInt32($bytes, $section + 16)
        if ($Address -ge $start -and $Address -lt ($start + $size)) {
            return [int]([BitConverter]::ToUInt32($bytes, $section + 20) + $Address - $start)
        }
    }
    throw "Unexpected PE virtual address $Address."
}

function Read-PeName([int]$Offset) {
    $end = [Array]::IndexOf($bytes, [byte]0, $Offset)
    if ($end -lt $Offset) { throw 'Unterminated PE name.' }
    [Text.Encoding]::ASCII.GetString($bytes, $Offset, $end - $Offset)
}

$loadConfig = To-Offset ([BitConverter]::ToUInt32($bytes, $dirs + 8 * 10))
$guardFlagsOffset = if ($is32) { 88 } else { 144 }
if (!($flags -band 0x4000) -or [BitConverter]::ToUInt32($bytes, $loadConfig) -lt ($guardFlagsOffset+4) -or
    ([BitConverter]::ToUInt32($bytes, $loadConfig + $guardFlagsOffset) -band 0x500) -ne 0x500) { throw 'Missing CFG instrumentation.' }
$cfgBase = if ($is32) { 72 } else { 112 }
$stride = if ($is32) { 4 } else { 8 }
foreach ($index in 0..3) {
    $offset = $loadConfig + $cfgBase + $stride * $index
    $value = if ($is32) { [BitConverter]::ToUInt32($bytes,$offset) } else { [BitConverter]::ToUInt64($bytes,$offset) }
    $expected = $index -ne 1 -or $Architecture -eq 'x64'
    if ([bool]$value -ne $expected) { throw "Invalid CFG field $index for $Architecture." }
}
if (![BitConverter]::ToUInt32($bytes,$dirs + 8 * 5 + 4)) { throw 'Missing base relocations.' }
$export = To-Offset ([BitConverter]::ToUInt32($bytes, $dirs))
$exportCount = [BitConverter]::ToUInt32($bytes, $export + 24)
$exportNames = To-Offset ([BitConverter]::ToUInt32($bytes, $export + 32))
$exports = for ($i = 0; $i -lt $exportCount; $i++) {
    Read-PeName (To-Offset ([BitConverter]::ToUInt32($bytes, $exportNames + 4 * $i)))
}
if (Compare-Object @('beNotified', 'getFuncsArray', 'getName', 'isUnicode', 'messageProc', 'setInfo') $exports -CaseSensitive) {
    throw 'The Notepad++ plugin exports are incorrect.'
}

$entry = To-Offset ([BitConverter]::ToUInt32($bytes, $dirs + 8))
$imports = while ($address = [BitConverter]::ToUInt32($bytes, $entry + 12)) {
    Read-PeName (To-Offset $address)
    $entry += 20
}
foreach ($imported in $imports) {
    if ($imported -notmatch '^(kernel32|ntdll|comctl32|msvcrt|ole32|shell32|user32|shlwapi|xmllite|ucrtbase|api-ms-win-crt-[a-z0-9-]+)\.dll$') {
        throw "Unexpected imported DLL $imported."
    }
}
$version = (Get-Item -LiteralPath $name).VersionInfo
if ($version.FileVersion -ne '1.1.2.0' -or $version.ProductVersion -ne '1.1.2.0' -or
    $version.OriginalFilename -cne 'DocxReader.dll' -or $version.ProductName -cne 'DocxReader') { throw 'Incorrect DLL metadata.' }
Write-Host "PASS $Architecture PE, ASLR/NX/CFG, version 1.1.2.0 and six plugin exports"
Write-Host "PASS system imports only ($($imports -join ', '))"
Write-Host "$($bytes.Length) bytes, SHA-256 $((Get-FileHash -LiteralPath $name).Hash)"
