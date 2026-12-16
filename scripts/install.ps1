
$ErrorActionPreference = "Stop"

$Repo = "zhouwenqi/pkg-lock"

if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
    throw "LOCALAPPDATA environment variable is not available."
}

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
    # Get release information
    $Headers = @{
        "Accept" = "application/vnd.github+json"
        "User-Agent" = "pkg-lock-installer"
    }

    if ([string]::IsNullOrWhiteSpace($Version)) {
        Write-Info "Getting latest release..."

        $ApiUrl = "https://api.github.com/repos/$Repo/releases/latest"
    }
    else {
        $Version = $Version.Trim()

        if ($Version -notmatch '^v') {
            $Version = "v$Version"
        }

        Write-Info "Getting release $Version..."

        $ApiUrl = "https://api.github.com/repos/$Repo/releases/tags/$Version"
    }

    $Release = Invoke-RestMethod -Uri $ApiUrl -Headers $Headers

    if (-not $Release) {
        throw "GitHub API returned an empty release response."
    }

    if ([string]::IsNullOrWhiteSpace($Release.tag_name)) {
        throw "Release tag_name is missing. Check whether the GitHub Release exists."
    }

    $Version = $Release.tag_name

    Write-Info "Found release $Version."

    # Detect architecture
    $Architecture = $env:PROCESSOR_ARCHITECTURE

    switch ($Architecture.ToUpperInvariant()) {
        "AMD64" {
            $Target = "x86_64-pc-windows-msvc"
        }
        "ARM64" {
            $Target = "aarch64-pc-windows-msvc"
        }
        default {
            throw "Unsupported Windows architecture: $Architecture"
        }
    }

    # Find release asset
    $AssetName = "pkg-lock-$Target.zip"

    if (-not $Release.assets) {
        throw "No assets found in release $Version."
    }

    $Asset = $Release.assets |
        Where-Object { $_.name -eq $AssetName } |
        Select-Object -First 1

    if (-not $Asset) {
        throw "Release asset not found: $AssetName"
    }

    if ([string]::IsNullOrWhiteSpace($Asset.browser_download_url)) {
        throw "Download URL is missing for asset: $AssetName"
    }

    # Prepare temporary directory
    $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $ExtractDir = Join-Path $TempDir "extract"

    New-Item -ItemType Directory -Path $ExtractDir -Force | Out-Null

    try {
        $ZipFile = Join-Path $TempDir $AssetName

        # Download
        Write-Info "Downloading $AssetName..."

        Invoke-WebRequest `
            -Uri $Asset.browser_download_url `
            -Headers $Headers `
            -OutFile $ZipFile

        if (-not (Test-Path $ZipFile)) {
            throw "Download failed: archive file does not exist."
        }

        # Extract
        Write-Info "Extracting archive..."

        Expand-Archive -Path $ZipFile -DestinationPath $ExtractDir -Force

        $Executable = Join-Path $ExtractDir "pkg-lock.exe"

        if (-not (Test-Path $Executable)) {
            throw "Executable pkg-lock.exe not found in downloaded archive."
        }

        # Install
        Write-Info "Installing to $InstallDir..."

        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

        Copy-Item -Path $Executable -Destination $InstallDir -Force

    }
    finally {
        Remove-Item $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    # Update user PATH
    $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")

    if ([string]::IsNullOrWhiteSpace($UserPath)) {
        $Paths = @()
    }
    else {
        $Paths = @($UserPath -split ";" | Where-Object { $_ })
    }

    if ($InstallDir -notin $Paths) {
        $NewPath = (@($Paths) + $InstallDir) -join ";"

        # Persist PATH for future terminals
        [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")

        Write-Info "Added installation directory to user PATH."
    }

    # Update PATH in the current PowerShell session
    if (($env:Path -split ";") -notcontains $InstallDir) {
        $env:Path = "$InstallDir;$env:Path"
    }

    Write-Host ""
    Write-Success "pkg-lock $Version installed successfully!"
    Write-Host ""
    Write-Host "Installation directory: $InstallDir"
    Write-Host "Run: pkg-lock --help"
    Write-Host ""

    Write-Info "Restart your terminal to use pkg-lock."

}
catch {
    $ErrorRecord = $_

    Write-Host ""
    Write-ErrorMessage $ErrorRecord.Exception.Message

    if ($ErrorRecord.InvocationInfo) {
        Write-Host ""
        Write-Host "Location:" -ForegroundColor Yellow
        Write-Host "  Line: $($ErrorRecord.InvocationInfo.ScriptLineNumber)"
        Write-Host "  Code: $($ErrorRecord.InvocationInfo.Line.Trim())"
    }

    exit 1
}
