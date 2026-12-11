$ErrorActionPreference = 'Stop'

$repositoryUrl = 'https://github.com/waqqer/waqqer-vsc-cfg.git'
$archiveUrl = 'https://github.com/waqqer/waqqer-vsc-cfg/archive/refs/heads/main.zip'
$installDirectory = Join-Path $HOME 'waqqer-vsc-cfg'
$temporaryDirectory = $null

try {
    $git = Get-Command git -ErrorAction SilentlyContinue

    if (Test-Path -LiteralPath $installDirectory) {
        if (-not (Test-Path -LiteralPath (Join-Path $installDirectory 'configure.ps1') -PathType Leaf) -or
            -not (Test-Path -LiteralPath (Join-Path $installDirectory 'config') -PathType Container)) {
            throw "The destination already exists and is not a project checkout: $installDirectory"
        }

        if (-not $git) { throw 'Git is required to reuse the existing project checkout.' }
        $repositoryRoot = @(& $git.Source -C $installDirectory rev-parse --show-toplevel 2>$null)
        if ($LASTEXITCODE -ne 0 -or $repositoryRoot.Count -eq 0) {
            throw "The destination is not a Git clone: $installDirectory"
        }
        $remote = @(& $git.Source -C $installDirectory remote get-url origin 2>$null)
        if ($LASTEXITCODE -ne 0 -or $remote.Count -eq 0 -or $remote[0] -notmatch '(^|[:/])waqqer/waqqer-vsc-cfg(?:\.git)?$') {
            throw "The Git clone at '$installDirectory' does not point to waqqer/waqqer-vsc-cfg."
        }
        $projectDirectory = (Resolve-Path -LiteralPath $repositoryRoot[0]).Path
    }
    elseif ($git) {
        & $git.Source clone --depth 1 $repositoryUrl $installDirectory
        if ($LASTEXITCODE -ne 0) { throw 'Could not clone the project repository.' }
        $projectDirectory = $installDirectory
    }
    else {
        $temporaryDirectory = Join-Path $env:TEMP ('waqqer-vsc-cfg-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $temporaryDirectory | Out-Null
        $archivePath = Join-Path $temporaryDirectory 'project.zip'
        Invoke-WebRequest -Uri $archiveUrl -OutFile $archivePath
        Expand-Archive -LiteralPath $archivePath -DestinationPath $temporaryDirectory
        $projectDirectory = Join-Path $temporaryDirectory 'waqqer-vsc-cfg-main'
        Write-Host 'Git was not found. Running a temporary copy; Update profiles requires a Git clone.' -ForegroundColor Yellow
    }

    $configureScript = Join-Path $projectDirectory 'configure.ps1'
    if (-not (Test-Path -LiteralPath $configureScript -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $projectDirectory 'config') -PathType Container)) {
        throw "The project files are incomplete: $projectDirectory"
    }

    $powershell = if ($PSVersionTable.PSEdition -eq 'Core') { Get-Command pwsh -ErrorAction Stop } else { Get-Command powershell.exe -ErrorAction Stop }
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $configureScript)
    if ($env:VSC_CONFIGURE_DEBUG -eq '1') { $arguments += '-d' }
    if (-not [string]::IsNullOrWhiteSpace($env:VSC_CONFIGURE_PATH)) { $arguments += @('-p', $env:VSC_CONFIGURE_PATH) }

    & $powershell.Source @arguments
    if ($LASTEXITCODE -ne 0) { throw "configure.ps1 finished with exit code $LASTEXITCODE." }
}
catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    throw
}
finally {
    if ($temporaryDirectory -and (Test-Path -LiteralPath $temporaryDirectory)) {
        Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}
