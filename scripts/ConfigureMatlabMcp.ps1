[CmdletBinding()]
param(
    [string]$MatlabExe,
    [string]$McpServer,
    [string]$McpTools,
    [int]$McpPort = 8000,
    [switch]$WhatIf
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir 'config.bat'
$ToolkitRoot = Join-Path $env:USERPROFILE '.matlab\agentic-toolkits'
$DefaultMcpServer = Join-Path $ToolkitRoot 'bin\matlab-mcp-core-server.exe'
$DefaultMcpTools = Join-Path $ToolkitRoot 'simulink\tools\tools.json'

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

function Test-Node {
    Write-Step 'Checking Node.js and npm'
    if (-not (Test-CommandExists 'node')) {
        if ($WhatIf) {
            Write-Host 'Would require Node.js on PATH.'
            return
        }
        Fail 'Node.js was not found on PATH. Install Node.js LTS, then rerun this configuration script.'
    }
    if (-not (Test-CommandExists 'npm')) {
        if ($WhatIf) {
            Write-Host 'Would require npm on PATH.'
            return
        }
        Fail 'npm was not found on PATH. Install Node.js LTS with npm, then rerun this configuration script.'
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
        Write-Host "Would download agenticToolkitInstaller.mltbx, install it in MATLAB, and run setupAgenticToolkit(""install"") to create: $ToolsPath"
        return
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

    $toolboxPath = Join-Path $env:TEMP $asset.name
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
    try {
        & $MatlabPath -batch $installCode
        if ($LASTEXITCODE -ne 0) {
            Fail "MATLAB setupAgenticToolkit failed. Install manually from https://github.com/matlab/simulink-agentic-toolkit, or rerun with -McpTools 'C:\path\to\tools.json'."
        }
    } finally {
        Remove-Item -LiteralPath $toolboxPath -Force -ErrorAction SilentlyContinue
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
    Test-Node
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
