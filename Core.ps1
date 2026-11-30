# Core.ps1

function Ensure-PsExec {
    if (-not $global:PsExecPath -or [string]::IsNullOrWhiteSpace([string]$global:PsExecPath)) {
        $baseDir = if ($PSScriptRoot) { $PSScriptRoot } elseif ($global:PSScriptRoot) { $global:PSScriptRoot } else { "D:\HELPER" }
        foreach ($cand in @(
            (Join-Path $baseDir "PsExec64.exe"),
            (Join-Path $baseDir "PsExec.exe"),
            (Join-Path $baseDir "Tools\PsExec64.exe"),
            (Join-Path $baseDir "Tools\PsExec.exe")
        )) {
            if (Test-Path -LiteralPath $cand) {
                $global:PsExecPath = $cand
                break
            }
        }
    }
    if (-not $global:PsExecPath -or -not (Test-Path -LiteralPath $global:PsExecPath)) {
        throw "Не найден PsExec64.exe или PsExec.exe."
    }
}

function Test-TcpPort {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComputerName,
        [int]$Port = 445,
        [int]$TimeoutMs = 1500
    )
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect($ComputerName, $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) { return $false }
        $client.EndConnect($async) | Out-Null
        return $true
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

function Mount-RemoteShare {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComputerName,
        [string]$ShareName = ("C" + [char]36)
    )
    $sharePath = "\\{0}\{1}" -f $ComputerName, $ShareName
    if (Test-Path -LiteralPath $sharePath -ErrorAction Stop) { return $sharePath }
    $out = cmd.exe /c ("net use {0} 2>&1" -f $sharePath)
    if (-not (Test-Path -LiteralPath $sharePath -ErrorAction SilentlyContinue)) {
        throw ("Нет доступа к {0}: {1}" -f $sharePath, ($out -join " "))
    }
    return $sharePath
}

function Connect-ToRemotePC {
    param(
        [string[]]$TargetPCs,
        [ScriptBlock]$OnStep
    )

    Ensure-PsExec
    $validPCs = @()

    foreach ($pc in @($TargetPCs)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }

        if ($OnStep) { & $OnStep "step" $target ("Проверка {0}..." -f $target) }

        if (Test-TcpPort -ComputerName $target -Port 445) {
            if ($OnStep) { & $OnStep "ok" $target "Порт SMB (445) открыт." }
            try {
                Mount-RemoteShare -ComputerName $target | Out-Null
                $validPCs += $target
            } catch {
                if ($OnStep) { & $OnStep "err" $target ('Ошибка доступа к C$: {0}' -f $_.Exception.Message) }
            }
        } else {
            if ($OnStep) { & $OnStep "err" $target "Порт 445 закрыт." }
        }
    }

    if ($validPCs.Count -eq 0) {
        throw "Нет доступных ПК."
    }

    return ,$validPCs
}

function Disconnect-RemotePC {
    param([string[]]$Session)
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $sharePath = "\\{0}\{1}" -f $target, ("C" + [char]36)
        cmd.exe /c ("net use {0} /delete /y >nul 2>&1" -f $sharePath) | Out-Null
    }
}

function Remove-PsExecNoiseFromText {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }

    $cleaned = $Text -replace "`r", "`n"
    $markers = @(
        "Connecting to ",
        "Starting PSEXESVC service",
        "Copying authentication key",
        "Connecting with PsExec service",
        "Starting powershell.exe",
        "powershell.exe exited on ",
        "PsExec v",
        "Copyright "
    )

    $outParts = @()
    foreach ($line in ($cleaned -split "`n")) {
        $cur = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($cur)) { continue }
        $cutIdx = -1
        foreach ($m in $markers) {
            $idx = $cur.IndexOf($m, [System.StringComparison]::OrdinalIgnoreCase)
            if ($idx -ge 0 -and ($cutIdx -lt 0 -or $idx -lt $cutIdx)) {
                $cutIdx = $idx
            }
        }
        if ($cutIdx -ge 0) {
            $cur = $cur.Substring(0, $cutIdx).Trim()
        }
        if (-not [string]::IsNullOrWhiteSpace($cur) -and $cur -ne "System.Object[]") {
            $outParts += $cur
        }
    }
    return ($outParts -join "`n").Trim()
}

function Get-CleanRemoteLines {
    param($RawOutput)
    $clean = @()
    $inClixml = $false

    foreach ($item in @($RawOutput)) {
        if ($null -eq $item) { continue }
        $s = ([string]$item).Trim()
        if ([string]::IsNullOrWhiteSpace($s)) { continue }
        if ($s -eq "System.Object[]") { continue }

        if ($s -match "^#<\s*CLIXML" -or $s -match "^<Objs\b") {
            $inClixml = $true
            continue
        }
        if ($inClixml) {
            if ($s -match "</Objs>") { $inClixml = false }
            continue
        }

        $noNoise = Remove-PsExecNoiseFromText -Text $s
        if (-not [string]::IsNullOrWhiteSpace($noNoise)) {
            foreach ($part in ($noNoise -split "`n")) {
                $p = $part.Trim()
                if (-not [string]::IsNullOrWhiteSpace($p)) { $clean += $p }
            }
        }
    }

    return $clean
}

function ConvertFrom-RemoteJsonText {
    param($Lines)
    $joined = ((Get-CleanRemoteLines -RawOutput $Lines) -join "`n").Trim()
    if ([string]::IsNullOrWhiteSpace($joined)) { return $null }
    $startObj = $joined.IndexOfAny(@([char]'[', [char]'{'))
    if ($startObj -lt 0) { return $null }
    $candidate = $joined.Substring($startObj).Trim()
    try {
        return ($candidate | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        return $null
    }
}

function Invoke-RemoteScriptBlock {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComputerName,
        [Parameter(Mandatory = $true)]
        [ScriptBlock]$ScriptBlock,
        [object[]]$ArgumentList = @()
    )

    Ensure-PsExec

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $wrappedBody = "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; `$OutputEncoding = [System.Text.Encoding]::UTF8; `$ProgressPreference = 'SilentlyContinue'; " + $ScriptBlock.ToString()
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($wrappedBody))

    $argPart = ""
    if ($ArgumentList -and $ArgumentList.Count -gt 0) {
        $escapedArgs = foreach ($a in $ArgumentList) {
            if ($null -eq $a) {
                '$null'
            } elseif ($a -is [int] -or $a -is [long] -or $a -is [double]) {
                [string]$a
            } else {
                "'" + ([string]$a).Replace("'", "''") + "'"
            }
        }
        $argPart = " -Args " + ($escapedArgs -join ",")
    }

    $psCmd = "& { `$sb = [ScriptBlock]::Create([System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$encoded'))); & `$sb$argPart }"
    $psEncoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($psCmd))

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $global:PsExecPath
    $psi.Arguments = ("-accepteula -nobanner \\{0} -h powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand {1}" -f $ComputerName, $psEncoded)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $utf8NoBom
    $psi.StandardErrorEncoding = $utf8NoBom
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()

    $stdout = Remove-PsExecNoiseFromText -Text ($proc.StandardOutput.ReadToEnd())
    $stderr = Remove-PsExecNoiseFromText -Text ($proc.StandardError.ReadToEnd())
    $proc.WaitForExit()

    $rawLines = @()
    foreach ($chunk in @($stdout, $stderr)) {
        if (-not [string]::IsNullOrWhiteSpace($chunk)) {
            foreach ($l in ($chunk -split "`r`n|`n|`r")) {
                if (-not [string]::IsNullOrWhiteSpace($l)) { $rawLines += $l.Trim() }
            }
        }
    }

    return @(Get-CleanRemoteLines -RawOutput $rawLines)
}

function Invoke-ParallelRemote {
    param(
        [string[]]$ComputerNames,
        [ScriptBlock]$PerComputerBlock,
        [object[]]$ExtraArgs = @()
    )
    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($ComputerNames)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $r = & $PerComputerBlock $target $ExtraArgs
        if ($null -ne $r) {
            foreach ($item in @($r)) {
                if ($null -ne $item) { [void]$results.Add($item) }
            }
        }
    }
    return @($results)
}