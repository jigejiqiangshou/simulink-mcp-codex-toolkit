[CmdletBinding()]
param(
    [string]$MatlabExe,
    [string]$McpServer,
    [string]$McpTools,
    [int]$McpPort = 8000,
    [switch]$InstallNode,
    [ValidateSet('Prompt', 'Official', 'Aliyun')]
    [string]$NodeSource = 'Prompt',
    [switch]$WhatIf
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir 'config.bat'
$ToolkitRoot = Join-Path $env:USERPROFILE '.matlab\agentic-toolkits'
$DefaultMcpServer = Join-Path $ToolkitRoot 'bin\matlab-mcp-core-server.exe'
$DefaultMcpTools = Join-Path $ToolkitRoot 'simulink\tools\tools.json'
$AliyunNodeVersion = 'v24.11.1'

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "=== $Message ==="
}

function Fail {
    param([string]$Message)
    throw $Message
}

function Test-CommandExists {
    param([string]$Name)
    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Update-ProcessPath {
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = @($machinePath, $userPath) -join ';'
}

function Get-MatlabReleaseSortKey {
    param([string]$Path)
    $release = Split-Path (Split-Path $Path -Parent) -Parent | Split-Path -Leaf
    if ($release -match '^R(?<year>\d{4})(?<half>[ab])$') {
        $half = if ($Matches.half -eq 'b') { 2 } else { 1 }
        return [int]("{0}{1}" -f $Matches.year, $half)
    }
    return 0
}

function Find-MatlabInstallations {
    $roots = @('C:\Program Files\MATLAB', 'C:\Program Files (x86)\MATLAB')
    $found = New-Object System.Collections.Generic.List[string]
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root)) {
            continue
        }
        Get-ChildItem -LiteralPath $root -Directory -Filter 'R*' -ErrorAction SilentlyContinue | ForEach-Object {
            $candidate = Join-Path $_.FullName 'bin\matlab.exe'
            if (Test-Path -LiteralPath $candidate) {
                $found.Add($candidate)
            }
        }
    }
    return @($found | Sort-Object @{ Expression = { Get-MatlabReleaseSortKey $_ }; Descending = $true }, @{ Expression = { $_ }; Descending = $true })
}

function Select-MatlabExe {
    param([string]$Provided)

    Write-Step 'Detecting MATLAB'
    if ($Provided) {
        if (-not (Test-Path -LiteralPath $Provided -PathType Leaf)) {
            Fail "MATLAB_EXE was provided but does not exist: $Provided"
        }
        Write-Host "Using provided MATLAB: $Provided"
        return $Provided
    }

    $installations = @(Find-MatlabInstallations)
    if ($installations.Count -eq 0) {
        if ($WhatIf) {
            $fallback = 'C:\Program Files\MATLAB\R20XXx\bin\matlab.exe'
            Write-Host "Would fail if no MATLAB is installed. Using placeholder for dry run: $fallback"
            return $fallback
        }
        Fail "No MATLAB installation was found under C:\Program Files\MATLAB or C:\Program Files (x86)\MATLAB. Install MATLAB, or rerun with -MatlabExe 'C:\path\to\matlab.exe'."
    }

    if ($WhatIf) {
        Write-Host "Would prompt for MATLAB selection. Detected:"
        $installations | ForEach-Object { Write-Host "  $_" }
        return $installations[0]
    }

    if ($installations.Count -eq 1) {
        $answer = Read-Host "Use detected MATLAB '$($installations[0])'? [Y/n]"
        if ([string]::IsNullOrWhiteSpace($answer) -or $answer -match '^(y|yes)$') {
            return $installations[0]
        }
        Fail "MATLAB selection cancelled. Rerun with -MatlabExe if you want to provide a path manually."
    }

    Write-Host 'Detected MATLAB installations:'
    for ($i = 0; $i -lt $installations.Count; $i++) {
        Write-Host ("  [{0}] {1}" -f ($i + 1), $installations[$i])
    }
    while ($true) {
        $choice = Read-Host "Choose MATLAB version [1-$($installations.Count)]"
        $index = 0
        if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $installations.Count) {
            return $installations[$index - 1]
        }
        Write-Host 'Invalid selection. Enter one of the listed numbers.'
    }
}

function Get-NodeInstallSource {
    if ($NodeSource -ne 'Prompt') {
        return $NodeSource
    }
    if ($InstallNode) {
        return 'Aliyun'
    }

    while ($true) {
        $answer = Read-Host 'Choose Node.js 24 download source [A=Aliyun mirror, O=Official nodejs.org, default A]'
        if ([string]::IsNullOrWhiteSpace($answer) -or $answer -match '^(a|aliyun)$') {
            return 'Aliyun'
        }
        if ($answer -match '^(o|official)$') {
            return 'Official'
        }
        Write-Host 'Invalid selection. Enter A or O.'
    }
}

function Test-DownloadedNodeMsi {
    param(
        [string]$MsiPath,
        [string]$ShasumsUri,
        [string]$MsiName
    )

    $shasums = $null
    try {
        $shasums = Invoke-WebRequest -Uri $ShasumsUri -UseBasicParsing
    } catch {
        Write-Host "WARN: Node.js MSI checksum verification was not completed: $($_.Exception.Message)"
        return
    }

    $line = @($shasums.Content -split "`n" | Where-Object { $_ -match [regex]::Escape($MsiName) } | Select-Object -First 1)
    if (-not $line) {
        Write-Host "WARN: Could not find $MsiName in SHASUMS256.txt. Continuing without checksum verification."
        return
    }
    $expected = ($line.Trim() -split '\s+')[0]
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $MsiPath).Hash.ToLowerInvariant()
    if ($actual -ne $expected.ToLowerInvariant()) {
        Fail "Downloaded Node.js MSI checksum mismatch. Expected $expected but got $actual."
    }
    Write-Host 'Node.js MSI checksum verified.'
}

function Get-NodeDownloadInfo {
    param([string]$Source)

    if ($Source -eq 'Aliyun') {
        $version = $AliyunNodeVersion
        $baseUri = "https://mirrors.aliyun.com/nodejs-release/$version"
        $msiName = "node-$version-x64.msi"
        return [pscustomobject]@{
            Source = 'Aliyun'
            Version = $version
            MsiName = $msiName
            MsiUri = "$baseUri/$msiName"
            ShasumsUri = "$baseUri/SHASUMS256.txt"
        }
    }

    $indexUri = 'https://nodejs.org/dist/index.json'
    Write-Host "Downloading Node.js release index from $indexUri"
    $releases = Invoke-RestMethod -Uri $indexUri
    $release = @($releases | Where-Object {
        $_.version -match '^v24\.' -and $_.files -contains 'win-x64-msi'
    } | Sort-Object { [version]($_.version.TrimStart('v')) } -Descending | Select-Object -First 1)
    if (-not $release) {
        Fail 'No official Node.js 24 win-x64 MSI release was found. Install Node.js 24 manually from https://nodejs.org/ and rerun this script.'
    }
    $msiName = "node-$($release.version)-x64.msi"
    $baseUri = "https://nodejs.org/dist/$($release.version)"
    return [pscustomobject]@{
        Source = 'Official'
        Version = $release.version
        MsiName = $msiName
        MsiUri = "$baseUri/$msiName"
        ShasumsUri = "$baseUri/SHASUMS256.txt"
    }
}

function Install-NodeJs24 {
    Write-Step 'Installing Node.js 24'
    if ($WhatIf) {
        Write-Host "Would ask for a Node.js download source, or use -NodeSource. Aliyun installs fixed stable $AliyunNodeVersion; Official installs latest v24.x."
        return
    }

    $source = Get-NodeInstallSource
    $download = Get-NodeDownloadInfo -Source $source
    $msiPath = Join-Path $env:TEMP $download.MsiName
    Write-Host "Selected Node.js source: $($download.Source)"
    Write-Host "Selected Node.js version: $($download.Version)"
    Write-Host "Downloading $($download.MsiUri)"
    Invoke-WebRequest -Uri $download.MsiUri -OutFile $msiPath
    Test-DownloadedNodeMsi -MsiPath $msiPath -ShasumsUri $download.ShasumsUri -MsiName $download.MsiName

    Write-Host 'Running Node.js MSI installer silently. Administrator approval may be required.'
    $process = Start-Process -FilePath 'msiexec.exe' -ArgumentList @('/i', $msiPath, '/quiet', '/norestart') -Wait -PassThru
    Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
    if ($process.ExitCode -ne 0) {
        Fail "Node.js MSI installer failed with exit code $($process.ExitCode). Install Node.js 24 manually from https://nodejs.org/ and rerun this script."
    }
    Update-ProcessPath
}

function Ensure-Node {
    $missing = @()
    if (-not (Test-CommandExists 'node')) {
        $missing += 'node'
    }
    if (-not (Test-CommandExists 'npm')) {
        $missing += 'npm'
    }

    if ($missing.Count -gt 0) {
        if ($WhatIf) {
            Write-Host "Would require/install Node.js 24 because these commands are missing: $($missing -join ', ')"
            return
        }
        if (-not $InstallNode) {
            $answer = Read-Host "Missing $($missing -join ', '). Download and silently install Node.js 24 now? [Y/n]"
            if (-not ([string]::IsNullOrWhiteSpace($answer) -or $answer -match '^(y|yes)$')) {
                Fail 'Node.js/npm is required because supergateway_fixed uses npm dependencies. Install Node.js 24 manually from https://nodejs.org/ or rerun with -InstallNode.'
            }
        }
        Install-NodeJs24
        $missingAfterInstall = @()
        if (-not (Test-CommandExists 'node')) {
            $missingAfterInstall += 'node'
        }
        if (-not (Test-CommandExists 'npm')) {
            $missingAfterInstall += 'npm'
        }
        if ($missingAfterInstall.Count -gt 0) {
            Fail "Node.js installation completed, but these commands are still missing from PATH: $($missingAfterInstall -join ', '). Open a new terminal or install Node.js 24 manually, then rerun this script."
        }
    }

    $nodeVersion = (& node --version) 2>$null
    $npmVersion = (& npm --version) 2>$null
    Write-Host "Node: $nodeVersion"
    Write-Host "npm:  $npmVersion"
    if (Test-CommandExists 'nvm') {
        Write-Host 'nvm was detected. This script will use the currently active Node version.'
    }
}

function Invoke-ExeProbe {
    param(
        [string]$Path,
        [string[]]$Arguments
    )
    foreach ($arg in $Arguments) {
        $stdout = [System.IO.Path]::GetTempFileName()
        $stderr = [System.IO.Path]::GetTempFileName()
        try {
            $process = Start-Process -FilePath $Path -ArgumentList $arg -NoNewWindow -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
            if (-not $process.WaitForExit(15000)) {
                Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
                continue
            }
            if ($process.ExitCode -eq 0) {
                return $true
            }
        } catch {
            continue
        } finally {
            Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction SilentlyContinue
        }
    }
    return $false
}

function Install-McpCoreServer {
    param([string]$TargetPath)

    if ($WhatIf) {
        Write-Host "Would download matlab/matlab-mcp-core-server latest Windows release asset to: $TargetPath"
        return
    }

    $targetDir = Split-Path -Parent $TargetPath
    New-Item -ItemType Directory -Path $targetDir -Force | Out-Null

    $releaseUri = 'https://api.github.com/repos/matlab/matlab-mcp-core-server/releases/latest'
    Write-Host "Downloading latest MATLAB MCP Core Server release metadata from $releaseUri"
    $release = Invoke-RestMethod -Uri $releaseUri -Headers @{ 'User-Agent' = 'simulink-mcp-toolkit-config' }
    $asset = @($release.assets | Where-Object {
        $_.name -match '(?i)(windows|win|x64|amd64).*\.exe$' -or $_.name -match '(?i)\.exe$'
    } | Select-Object -First 1)
    if (-not $asset) {
        $asset = @($release.assets | Where-Object {
            $_.name -match '(?i)(windows|win|x64|amd64).*\.zip$'
        } | Select-Object -First 1)
    }
    if (-not $asset) {
        Fail "No Windows executable or zip asset was found in the latest matlab/matlab-mcp-core-server release. Download it manually from https://github.com/matlab/matlab-mcp-core-server/releases/latest, or rerun with -McpServer 'C:\path\to\matlab-mcp-core-server.exe'."
    }

    $downloadPath = Join-Path $env:TEMP $asset.name
    Write-Host "Downloading $($asset.name)"
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $downloadPath -Headers @{ 'User-Agent' = 'simulink-mcp-toolkit-config' }

    if ($downloadPath -match '\.zip$') {
        $extractDir = Join-Path $env:TEMP ("matlab-mcp-core-server-" + [guid]::NewGuid().ToString('N'))
        Expand-Archive -LiteralPath $downloadPath -DestinationPath $extractDir -Force
        $exe = Get-ChildItem -LiteralPath $extractDir -Recurse -Filter 'matlab-mcp-core-server.exe' | Select-Object -First 1
        if (-not $exe) {
            Fail "Downloaded release zip did not contain matlab-mcp-core-server.exe. Download manually from https://github.com/matlab/matlab-mcp-core-server/releases/latest, or rerun with -McpServer."
        }
        Copy-Item -LiteralPath $exe.FullName -Destination $TargetPath -Force
        Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        Copy-Item -LiteralPath $downloadPath -Destination $TargetPath -Force
    }
    Remove-Item -LiteralPath $downloadPath -Force -ErrorAction SilentlyContinue
}

function Resolve-McpCoreServer {
    param([string]$Provided)

    Write-Step 'Checking MATLAB MCP Core Server'
    $path = if ($Provided) { $Provided } else { $DefaultMcpServer }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        if ($Provided) {
            Fail "MCP server path was provided but does not exist: $path"
        }
        Install-McpCoreServer -TargetPath $path
        if ($WhatIf) {
            return $path
        }
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Fail "MCP server was not installed: $path"
    }
    if ($WhatIf) {
        Write-Host "Would probe MCP server executable: $path"
        return $path
    }
    if (-not (Invoke-ExeProbe -Path $path -Arguments @('--help', '-h', '--version', 'version'))) {
        Write-Host "WARN: MCP server exists but did not return success for --help/-h/--version probes. Continuing because the executable exists."
    }
    Write-Host "MCP server: $path"
    return $path
}

function Install-SimulinkToolkit {
    param(
        [string]$MatlabPath,
        [string]$ToolsPath
    )

    if ($WhatIf) {
        Write-Host "Would run setupAgenticToolkit(""install"") if available; otherwise download agenticToolkitInstaller.mltbx and try MATLAB batch installation."
        return
    }

    $setupCode = @"
try
    if exist('setupAgenticToolkit', 'file') ~= 2
        exit(2);
    end
    setupAgenticToolkit("install");
catch ME
    disp(getReport(ME, 'extended', 'hyperlinks', 'off'));
    exit(1);
end
exit(0);
"@
    Write-Host 'Checking whether setupAgenticToolkit is already installed.'
    & $MatlabPath -batch $setupCode
    if ($LASTEXITCODE -eq 0) {
        return
    }
    if ($LASTEXITCODE -eq 1) {
        Fail "setupAgenticToolkit exists but failed while installing toolkit files. Run setupAgenticToolkit(""install"") in the MATLAB Command Window to see the full MATLAB error, then rerun this script."
    }

    $releaseUri = 'https://api.github.com/repos/matlab/simulink-agentic-toolkit/releases/latest'
    Write-Host "Downloading latest Simulink Agentic Toolkit release metadata from $releaseUri"
    $release = Invoke-RestMethod -Uri $releaseUri -Headers @{ 'User-Agent' = 'simulink-mcp-toolkit-config' }
    $asset = @($release.assets | Where-Object {
        $_.name -eq 'agenticToolkitInstaller.mltbx' -or $_.name -match '(?i)\.mltbx$'
    } | Select-Object -First 1)
    if (-not $asset) {
        Fail "No agenticToolkitInstaller.mltbx asset was found in the latest Simulink Agentic Toolkit release. Download it manually from https://github.com/matlab/simulink-agentic-toolkit/releases/latest, install it in MATLAB, run setupAgenticToolkit(""install""), or rerun with -McpTools."
    }

    $fallbackDir = Join-Path $ToolkitRoot 'installers'
    New-Item -ItemType Directory -Path $fallbackDir -Force | Out-Null
    $toolboxPath = Join-Path $fallbackDir $asset.name
    Write-Host "Downloading $($asset.name)"
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $toolboxPath -Headers @{ 'User-Agent' = 'simulink-mcp-toolkit-config' }

    $matlabToolboxPath = $toolboxPath.Replace('\', '/').Replace("'", "''")
    $installCode = @"
try
    matlab.addons.toolbox.installToolbox('$matlabToolboxPath', true);
    setupAgenticToolkit("install");
catch ME
    disp(getReport(ME, 'extended', 'hyperlinks', 'off'));
    exit(1);
end
exit(0);
"@
    Write-Host 'Running MATLAB setupAgenticToolkit. This can take several minutes.'
    & $MatlabPath -batch $installCode
    if ($LASTEXITCODE -ne 0) {
        Fail "MATLAB setupAgenticToolkit failed. The installer was kept at: $toolboxPath. Manual fallback: double-click that .mltbx or download it from https://github.com/matlab/simulink-agentic-toolkit/releases/latest, then run setupAgenticToolkit(""install"") in the MATLAB Command Window. After tools.json is created, rerun this script."
    }
}

function Resolve-SimulinkTools {
    param(
        [string]$Provided,
        [string]$MatlabPath
    )

    Write-Step 'Checking Simulink Agentic Toolkit tools.json'
    $path = if ($Provided) { $Provided } else { $DefaultMcpTools }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        if ($Provided) {
            Fail "MCP tools path was provided but does not exist: $path"
        }
        Install-SimulinkToolkit -MatlabPath $MatlabPath -ToolsPath $path
        if ($WhatIf) {
            return $path
        }
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Fail "Simulink tools.json was not found at $path. Install Simulink Agentic Toolkit from https://github.com/matlab/simulink-agentic-toolkit, or rerun with -McpTools 'C:\path\to\tools.json'."
    }
    $item = Get-Item -LiteralPath $path
    if ($item.Length -le 0) {
        Fail "Simulink tools.json exists but is empty: $path"
    }
    Write-Host "Simulink tools: $path"
    return $path
}

function Write-Config {
    param(
        [string]$MatlabPath,
        [string]$ServerPath,
        [string]$ToolsPath,
        [int]$Port
    )

    Write-Step 'Writing scripts\config.bat'
    $content = @(
        '@echo off',
        '',
        "set `"MATLAB_EXE=$MatlabPath`"",
        "set `"MCP_SERVER=$ServerPath`"",
        "set `"MCP_TOOLS=$ToolsPath`"",
        "set `"MCP_PORT=$Port`""
    ) -join [Environment]::NewLine

    if ($WhatIf) {
        Write-Host "Would write $ConfigPath with:"
        Write-Host $content
        return
    }

    if (Test-Path -LiteralPath $ConfigPath) {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backup = "$ConfigPath.bak-$stamp"
        Copy-Item -LiteralPath $ConfigPath -Destination $backup -Force
        Write-Host "Backed up existing config.bat to $backup"
    }
    Set-Content -LiteralPath $ConfigPath -Value $content -Encoding ASCII
}

try {
    Write-Host 'MATLAB/Simulink MCP automatic configuration'
    Write-Host "Script directory: $ScriptDir"

    $resolvedMatlab = Select-MatlabExe -Provided $MatlabExe
    Write-Step 'Checking Node.js and npm'
    Ensure-Node
    $resolvedServer = Resolve-McpCoreServer -Provided $McpServer
    $resolvedTools = Resolve-SimulinkTools -Provided $McpTools -MatlabPath $resolvedMatlab
    Write-Config -MatlabPath $resolvedMatlab -ServerPath $resolvedServer -ToolsPath $resolvedTools -Port $McpPort

    Write-Step 'Configuration summary'
    Write-Host "MATLAB_EXE = $resolvedMatlab"
    Write-Host "MCP_SERVER = $resolvedServer"
    Write-Host "MCP_TOOLS  = $resolvedTools"
    Write-Host "MCP_PORT   = $McpPort"
    Write-Host ''
    Write-Host 'Confirm these three paths exist, then run scripts\StartMatlabMcp.bat and report the MATLAB and gateway window output.'
    exit 0
} catch {
    Write-Host ''
    Write-Host 'ERROR:'
    Write-Host $_.Exception.Message
    exit 1
}
