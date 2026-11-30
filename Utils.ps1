# Utils.ps1
# --- ГЛОБАЛЬНЫЕ ПЕРЕМЕННЫЕ ---
$global:HistoryFile = "$env:LOCALAPPDATA\RemoteHelper\history.json"
$global:PCHistory = @()
$global:InstallerDir = Join-Path $PSScriptRoot "Installers"
$global:PSSession = @()
$global:LogDir = "C:\Logs"

$global:InstallerKeysFile = "$env:LOCALAPPDATA\RemoteHelper\installer_keys.json"
$global:InstallerKeys = @{}

function Get-LogFilePath {
    param([string]$TargetPC = "General")

    if (-not (Test-Path -LiteralPath $global:LogDir)) {
        New-Item -ItemType Directory -Path $global:LogDir -Force | Out-Null
    }

    if ([string]::IsNullOrWhiteSpace($TargetPC) -or $TargetPC -match '[, ]+') {
        $safeName = "General"
    } else {
        $safeName = $TargetPC -replace '[\\/:*?"<>|]', '_'
    }

    $dateStamp = Get-Date -Format 'yyyy-MM-dd'
    return (Join-Path $global:LogDir ("{0}_{1}.log" -f $safeName, $dateStamp))
}

function Write-UILog {
    param(
        $LogBox,
        [string]$Message,
        [string]$TargetPC = "General",
        $Color = [System.Drawing.Color]::LightGreen,
        [switch]$Bold
    )

    if ($null -eq $LogBox -or $LogBox.IsDisposed) { return }

    $time = Get-Date -Format "HH:mm:ss"
    $pcPrefix = if ([string]::IsNullOrWhiteSpace($TargetPC) -or $TargetPC -eq "General") {
        "[ОБЩЕЕ]"
    } else {
        "[$TargetPC]"
    }
    $logString = "[$time] $pcPrefix $Message"

    if ($LogBox -is [System.Windows.Forms.RichTextBox]) {
        $startIndex = $LogBox.TextLength
        $LogBox.AppendText("$logString`r`n")
        $LogBox.Select($startIndex, $logString.Length)
        $LogBox.SelectionColor = $Color
        if ($Bold) {
            $LogBox.SelectionFont = New-Object System.Drawing.Font($LogBox.Font, [System.Drawing.FontStyle]::Bold)
        } else {
            $LogBox.SelectionFont = $LogBox.Font
        }
        $LogBox.Select($LogBox.TextLength, 0)
        $LogBox.SelectionColor = $LogBox.ForeColor
        $LogBox.ScrollToCaret()
    } elseif ($LogBox -is [System.Windows.Forms.TextBoxBase]) {
        $LogBox.AppendText("$logString`r`n")
        $LogBox.SelectionStart = $LogBox.Text.Length
        $LogBox.ScrollToCaret()
    }

    $logFile = Get-LogFilePath -TargetPC $TargetPC
    if ($Color -eq [System.Drawing.Color]::Red) {
        ("[$time] $pcPrefix [ОШИБКА] $Message") | Out-File -FilePath $logFile -Append -Encoding utf8
    } else {
        $logString | Out-File -FilePath $logFile -Append -Encoding utf8
    }

    [System.Windows.Forms.Application]::DoEvents()
}

function Write-CommandHeader {
    param(
        $LogBox,
        [string]$CommandTitle,
        [string]$TargetPC = "General"
    )
    Write-UILog -LogBox $LogBox -Message ("▶ Команда: {0}" -f $CommandTitle) -TargetPC $TargetPC -Color ([System.Drawing.Color]::FromArgb(137, 180, 250)) -Bold
}

function Write-SuccessLog {
    param(
        $LogBox,
        [string]$Message,
        [string]$TargetPC = "General"
    )
    Write-UILog -LogBox $LogBox -Message ("✔ {0}" -f $Message) -TargetPC $TargetPC -Color ([System.Drawing.Color]::FromArgb(166, 227, 161))
}

function Write-ErrorLog {
    param(
        $LogBox,
        [string]$Message,
        [string]$TargetPC = "General"
    )
    Write-UILog -LogBox $LogBox -Message ("✖ {0}" -f $Message) -TargetPC $TargetPC -Color ([System.Drawing.Color]::FromArgb(243, 139, 168))
}

function Write-StepLog {
    param(
        $LogBox,
        [string]$Message,
        [string]$TargetPC = "General"
    )
    Write-UILog -LogBox $LogBox -Message $Message -TargetPC $TargetPC -Color ([System.Drawing.Color]::FromArgb(249, 226, 175))
}

function Load-PCHistory {
    if (Test-Path -LiteralPath $global:HistoryFile) {
        try {
            $historyData = Get-Content -LiteralPath $global:HistoryFile -Raw -ErrorAction Stop | ConvertFrom-Json
            $global:PCHistory = @($historyData | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        } catch {
            $global:PCHistory = @()
        }
    }
}

function Add-PCHistory {
    param([string]$PCString)
    if ([string]::IsNullOrWhiteSpace($PCString)) { return }

    $cleaned = $PCString.Trim()
    $global:PCHistory = @($cleaned) + @($global:PCHistory | Where-Object { $_ -ne $cleaned })
    if ($global:PCHistory.Count -gt 10) {
        $global:PCHistory = $global:PCHistory[0..9]
    }

    $dir = Split-Path -Path $global:HistoryFile -Parent
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $global:PCHistory | ConvertTo-Json | Out-File -FilePath $global:HistoryFile -Encoding utf8
}

function Load-InstallerKeys {
    if (Test-Path -LiteralPath $global:InstallerKeysFile) {
        try {
            $json = Get-Content -LiteralPath $global:InstallerKeysFile -Raw -ErrorAction Stop | ConvertFrom-Json
            $global:InstallerKeys = @{}
            if ($null -ne $json) {
                $json.PSObject.Properties | ForEach-Object {
                    $global:InstallerKeys[$_.Name] = [string]$_.Value
                }
            }
        } catch {
            $global:InstallerKeys = @{}
        }
    }
}

function Save-InstallerKeys {
    $dir = Split-Path -Path $global:InstallerKeysFile -Parent
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $global:InstallerKeys | ConvertTo-Json | Out-File -FilePath $global:InstallerKeysFile -Encoding utf8
}