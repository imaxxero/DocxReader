param([switch]$DebugTools)
$ErrorActionPreference = 'Stop'
if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'Arm64' -or
    $env:RUNNER_ARCH -ne 'ARM64') { throw 'Native ARM64 Windows runner required.' }
$work = (New-Item -ItemType Directory 'build/ci-inputs' -Force).FullName
function Expand-VerifiedZip($url, $digest, $name) {
    if ($digest -notmatch '^[0-9a-f]{64}$') { throw "Missing SHA-256 for $name" }
    $archive = Join-Path $work "$name.zip"
    Invoke-WebRequest -Uri $url -OutFile $archive
    if ((Get-FileHash $archive).Hash -ne $digest) { throw "SHA-256 mismatch for $name" }
    Expand-Archive -LiteralPath $archive -DestinationPath "$work/$name"
}
function Read-ArtifactMember($repo, $id, $expectedName, $member, $target, [switch]$ExactPath) {
    if ($id -notmatch '^[1-9][0-9]*$') { throw 'Expected a numeric artifact ID.' }
    $endpoint = "https://api.github.com/repos/$repo/actions/artifacts/$id"
    $headers = @{ Authorization = "Bearer $env:GH_TOKEN"; Accept = 'application/vnd.github+json' }
    $meta = Invoke-RestMethod $endpoint -Headers $headers
    if ($meta.expired -or ($expectedName -and $meta.name -ine $expectedName) -or
        $meta.digest -notmatch '^sha256:([0-9a-f]{64})$') { throw "Unexpected or expired artifact $id" }
    $hash = $Matches[1]
    if ($expectedName) {
        $origin = Invoke-RestMethod "https://api.github.com/repos/$repo" -Headers $headers
        if ($meta.workflow_run.head_repository_id -ne $origin.id -or
            $meta.workflow_run.head_branch -ne $origin.default_branch) { throw 'Select an official default-branch build.' }
    }
    $bundle = Join-Path $work "artifact-$id.zip"
    Invoke-WebRequest "$endpoint/zip" -Headers $headers -OutFile $bundle
    if ((Get-FileHash $bundle).Hash -ne $hash) { throw 'Actions artifact digest mismatch.' }
    $z = [IO.Compression.ZipFile]::OpenRead($bundle)
    try {
        $matchesFound = @($z.Entries | Where-Object {
            if ($ExactPath) { $_.FullName -ceq $member } else { $_.Name -ieq $member }
        })
        if ($matchesFound.Count -ne 1) { throw "Expected one $member in artifact $id" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($matchesFound[0], (Join-Path $work $target))
    } finally { $z.Dispose() }
    Write-Host "Verified $repo artifact $id SHA-256 $hash"
}
if ($DebugTools) {
    $catalog = "$work/upstream-arm64.json"
    Invoke-WebRequest 'https://raw.githubusercontent.com/notepad-plus-plus/nppPluginList/ab8a42d1734541c79fd57dfff4720a2901041c4e/src/pl.arm64.json' -OutFile $catalog
    if ((Get-FileHash $catalog).Hash -ne '170faaad9723ad2f66797010c80bce31622e028e8c4e5433218667e9f2ab0708') { throw 'Official catalog snapshot mismatch.' }
    Read-ArtifactMember 'notepad-plus-plus/notepad-plus-plus' $env:NPP_DEBUG_ID 'Notepad++.MSVC.ARM64.Debug' 'notepad++.exe' 'notepad-debug.exe'
    Read-ArtifactMember 'notepad-plus-plus/wingup' $env:GUP_DEBUG_ID 'gup_exe_arm64_dbg' 'GUP.exe' 'gup-debug.exe'
    return
}
Expand-VerifiedZip 'https://ziglang.org/download/0.15.2/zig-aarch64-windows-0.15.2.zip' 'b926465f8872bf983422257cd9ec248bb2b270996fbe8d57872cca13b56fc370' 'zig'
$nppName = 'npp.8.9.9.1.portable.arm64.zip'
$release = Invoke-RestMethod 'https://api.github.com/repos/notepad-plus-plus/notepad-plus-plus/releases/tags/v8.9.9.1'
$asset = @($release.assets | Where-Object name -ceq $nppName)
if ($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:([a-f0-9]{64})$') { throw 'Official portable asset digest unavailable.' }
Expand-VerifiedZip $asset[0].browser_download_url $Matches[1] 'portable'

if ($env:CANDIDATE_ID) {
    $package = 'DocxReader-1.1.2-arm64-plugins-admin.zip'
    Read-ArtifactMember $env:GITHUB_REPOSITORY $env:CANDIDATE_ID '' $package $package -ExactPath
}

