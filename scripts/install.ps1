
$ErrorActionPreference = "Stop"

$Repo = "zhouwenqi/pkg-lock"
$InstallDir = Join-Path $env:LOCALAPPDATA "pkg-lock\bin"
$Version = $env:PKG_LOCK_VERSION

function Write-Info($Message) {
    Write-Host "[INFO] " -ForegroundColor Cyan -NoNewline
    Write-Host $Message
}

function Write-Success($Message) {
    Write-Host "[SUCCESS] " -ForegroundColor Green -NoNewline
    Write-Host $Message
}

function Write-ErrorMessage($Message) {
    Write-Host "[ERROR] " -ForegroundColor Red -NoNewline
    Write-Host $Message
}

try {
    if (-not $Version) {
        Write-Info "Getting latest release..."
        $Release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest"
        $Version = $Release.tag_name
    }
    else {
        if ($Version -notmatch '^v') {
            $Version = "v$Version"
        }

        $Release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/tags/$Version"
    }

    $Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()

    switch ($Architecture) {
        "X64"   { $Target = "x86_64-pc-windows-msvc" }
        "Arm64" { $Target = "aarch64-pc-windows-msvc" }
        default { throw "Unsupported architecture: $Architecture" }
    }

    $AssetName = "pkg-lock-$Target.zip"
    $Asset = $Release.assets | Where-Object { $_.name -eq $AssetName } | Select-Object -First 1

    if (-not $Asset) {
        throw "Release asset not found: $AssetName"
    }

    $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $TempDir -Force | Out-Null

    try {
        $ZipFile = Join-Path $TempDir $AssetName

        Write-Info "Downloading $AssetName..."
        Invoke-WebRequest -Uri $Asset.browser_download_url -OutFile $ZipFile

        Write-Info "Installing to $InstallDir..."
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

        Expand-Archive -Path $ZipFile -DestinationPath $TempDir -Force

        Copy-Item (Join-Path $TempDir "pkg-lock.exe") $InstallDir -Force

    }
    finally {
        Remove-Item $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $Paths = @($UserPath -split ";" | Where-Object { $_ })

    if ($InstallDir -notin $Paths) {
        $NewPath = (@($Paths) + $InstallDir) -join ";"
        [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
        Write-Info "Added installation directory to user PATH."
    }

    Write-Success "pkg-lock $Version installed successfully!"
    Write-Host ""
    Write-Host "Installation directory: $InstallDir"
    Write-Host "Run: pkg-lock --help"
    Write-Host ""
    Write-Info "Restart your terminal to use pkg-lock."

}
catch {
    Write-ErrorMessage $_.Exception.Message
    exit 1
}
