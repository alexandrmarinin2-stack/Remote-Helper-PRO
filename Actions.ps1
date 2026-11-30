# Actions.ps1

function Test-IsLocalAdmin {
    try {
        $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $p = New-Object System.Security.Principal.WindowsPrincipal($id)
        return [bool]$p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Copy-RemoteInstaller {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )
    if (-not (Test-Path -LiteralPath $FilePath)) {
        throw ("Файл установщика не найден: {0}" -f $FilePath)
    }
    $fileName = [System.IO.Path]::GetFileName($FilePath)

    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($FilePath, $fileName) -PerComputerBlock {
        param($pcName, $argsArr)
        $srcFile = [string]$argsArr[0]
        $fName = [string]$argsArr[1]
        $remoteDest = "\\" + $pcName + "\C$\Windows\Temp\" + $fName
        try {
            Copy-Item -LiteralPath $srcFile -Destination $remoteDest -Force -ErrorAction Stop
            [PSCustomObject]@{
                PSComputerName = $pcName
                Status         = "ok"
                Output         = ("Файл {0} скопирован в C:\Windows\Temp\" -f $fName)
            }
        } catch {
            [PSCustomObject]@{
                PSComputerName = $pcName
                Status         = "err"
                Output         = ("Ошибка копирования: {0}" -f $_.Exception.Message)
            }
        }
    })
}

function Install-RemoteMsi {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$FilePath,
        [string]$Arguments = "/qn /norestart"
    )
    $copied = @(Copy-RemoteInstaller -Session $Session -FilePath $FilePath)
    $results = [System.Collections.Generic.List[object]]::new()
    $fileName = [System.IO.Path]::GetFileName($FilePath)

    foreach ($c in $copied) {
        if ($c.Status -ne "ok") {
            [void]$results.Add($c)
            continue
        }
        $pcName = $c.PSComputerName
        $remoteTarget = "C:\Windows\Temp\{0}" -f $fileName
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($msiPath, $msiArgs)
            try {
                $p = Start-Process -FilePath "msiexec.exe" -ArgumentList ("/i `"{0}`" {1}" -f $msiPath, $msiArgs) -Wait -PassThru -ErrorAction Stop
                return ("CODE:{0}" -f $p.ExitCode)
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($remoteTarget, $Arguments)

        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка MSI: {0}" -f $matches[1]) })
        } elseif ($line -match "^CODE:(-?\d+)$") {
            $code = [int]$matches[1]
            $st = if ($code -eq 0 -or $code -eq 3010) { "ok" } else { "err" }
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = $st; Output = ("Код установки: {0}" -f $code) })
        } else {
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = ("Установка завершена: {0}" -f $line) })
        }
    }
    return @($results)
}

function Install-RemoteExe {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$FilePath,
        [string]$Arguments = "/S"
    )
    $copied = @(Copy-RemoteInstaller -Session $Session -FilePath $FilePath)
    $results = [System.Collections.Generic.List[object]]::new()
    $fileName = [System.IO.Path]::GetFileName($FilePath)

    foreach ($c in $copied) {
        if ($c.Status -ne "ok") {
            [void]$results.Add($c)
            continue
        }
        $pcName = $c.PSComputerName
        $remoteTarget = "C:\Windows\Temp\{0}" -f $fileName
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($exePath, $exeArgs)
            try {
                if ([string]::IsNullOrWhiteSpace($exeArgs)) {
                    $p = Start-Process -FilePath $exePath -Wait -PassThru -ErrorAction Stop
                } else {
                    $p = Start-Process -FilePath $exePath -ArgumentList $exeArgs -Wait -PassThru -ErrorAction Stop
                }
                return ("CODE:{0}" -f $p.ExitCode)
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($remoteTarget, $Arguments)

        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка запуска установщика: {0}" -f $matches[1]) })
        } elseif ($line -match "^CODE:(-?\d+)$") {
            $code = [int]$matches[1]
            $st = if ($code -eq 0 -or $code -eq 3010) { "ok" } else { "err" }
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = $st; Output = ("Код установки: {0}" -f $code) })
        } else {
            [void]$results.Add([PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = ("Установка завершена: {0}" -f $line) })
        }
    }
    return @($results)
}

function Get-RemoteSystemInfo {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            $os   = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $cs   = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
            $cpu  = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
            $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue | Select-Object -First 1
            $ip   = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                     Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
                     Select-Object -First 1 -ExpandProperty IPAddress)

            $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
            $wp = New-Object System.Security.Principal.WindowsPrincipal($id)
            $isAdm = $wp.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
            $adminLabel = if ($isAdm) { "Да (под администратором)" } else { "Нет (ограниченные права)" }

            $up = (Get-Date) - $os.LastBootUpTime
            $ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
            $serial = if ($bios -and $bios.SerialNumber) { $bios.SerialNumber.Trim() } else { "N/A" }
            $ipText = if ($ip) { $ip } else { "N/A" }
            $netScope = if ($cs.PartOfDomain) { "Домен: $($cs.Domain)" } else { "Рабочая группа: $($cs.Workgroup)" }
            $modelText = "$($cs.Manufacturer.Trim()) $($cs.Model.Trim())".Trim()

            $lines = @(
                "  • Имя ПК:          $($cs.Name)",
                "  • $netScope",
                "  • IP-адрес:        $ipText",
                "  • Пользователь:    $($id.Name)",
                "  • Администратор:   $adminLabel",
                "  • ОС:              $($os.Caption) ($($os.OSArchitecture), build $($os.BuildNumber))",
                "  • Процессор:       $($cpu.Name.Trim()) (ядер: $($cpu.NumberOfCores), потоков: $($cpu.NumberOfLogicalProcessors))",
                "  • ОЗУ:             $ramGb ГБ",
                "  • Модель:          $modelText",
                "  • Серийный номер:  $serial",
                "  • Аптайм:          $([math]::Floor($up.TotalDays)) д. $($up.Hours) ч. $($up.Minutes) мин."
            )
            return ($lines -join "`n")
        }

        $info = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join "`n").Trim()
        if (-not $info) { $info = "Нет данных" }
        [PSCustomObject]@{ PSComputerName = $pcName; Info = $info }
    })
}

function Get-RemoteDiskSpace {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            $disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction Stop
            $parts = foreach ($d in $disks) {
                $freeGb = [math]::Round($d.FreeSpace / 1GB, 1)
                $sizeGb = [math]::Round($d.Size / 1GB, 1)
                "{0} {1}/{2} GB свободно" -f $d.DeviceID, $freeGb, $sizeGb
            }
            return ($parts -join " | ")
        }
        $text = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if (-not $text) { $text = "Нет данных о дисках" }
        [PSCustomObject]@{ PSComputerName = $pcName; Output = $text }
    })
}

function Get-RemoteInstalledApps {
    param([string[]]$Session)
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $out = Invoke-RemoteScriptBlock $target -ScriptBlock {
            param($cName)
            $paths = @(
                "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
                "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
            )
            $items = foreach ($p in $paths) {
                Get-ItemProperty -Path $p -ErrorAction SilentlyContinue |
                    Where-Object { $_.DisplayName -and $_.DisplayName.Trim() -ne "" } |
                    Select-Object @{N="PC";E={$cName}}, @{N="Name";E={$_.DisplayName}}, @{N="Version";E={$_.DisplayVersion}}, @{N="Publisher";E={$_.Publisher}}
            }
            $items | Sort-Object Name -Unique | ConvertTo-Json -Compress
        } -ArgumentList @($target)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Get-RemoteProcesses {
    param([string[]]$Session)
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $out = Invoke-RemoteScriptBlock $target -ScriptBlock {
            param($cName)
            Get-Process -ErrorAction Stop |
                Sort-Object WorkingSet64 -Descending |
                Select-Object -First 20 @{N="PC";E={$cName}}, Id, ProcessName, @{N="RAM_MB";E={[math]::Round($_.WorkingSet64 / 1MB, 1)}} |
                ConvertTo-Json -Compress
        } -ArgumentList @($target)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Stop-RemoteProcess {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        $ProcessId,
        [string]$ProcessName = ""
    )
    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($ProcessId, $ProcessName) -PerComputerBlock {
        param($pcName, $argsArr)
        $pidVal = $argsArr[0]
        $pNameVal = [string]$argsArr[1]
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($targetPid)
            try {
                Stop-Process -Id ([int]$targetPid) -Force -ErrorAction Stop
                return "OK:Процесс ID $targetPid завершён."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($pidVal)
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка завершения {0} ({1}): {2}" -f $pNameVal, $pidVal, $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = ("Процесс {0} (ID {1}) завершён." -f $pNameVal, $pidVal) }
        }
    })
}

function Get-RemoteServices {
    param(
        [string[]]$Session,
        [string]$Filter = ""
    )
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $out = Invoke-RemoteScriptBlock $target -ScriptBlock {
            param($cName, $flt)
            $svcs = Get-Service -ErrorAction Stop
            if ($flt -and $flt -ne "*") {
                $svcs = $svcs | Where-Object { $_.Name -like "*$flt*" -or $_.DisplayName -like "*$flt*" }
            }
            $svcs | Select-Object @{N="PC";E={$cName}}, Name, DisplayName, @{N="Status";E={$_.Status.ToString()}}, @{N="StartType";E={$_.StartType.ToString()}} |
                ConvertTo-Json -Compress
        } -ArgumentList @($target, $Filter)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Restart-RemoteService {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$ServiceName
    )
    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($ServiceName) -PerComputerBlock {
        param($pcName, $argsArr)
        $svcName = [string]$argsArr[0]
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($sName)
            try {
                Restart-Service -Name $sName -Force -ErrorAction Stop
                return "OK:Служба $sName перезапущена."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($svcName)
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка перезапуска службы {0}: {1}" -f $svcName, $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = ("Служба {0} перезапущена." -f $svcName) }
        }
    })
}

function Restart-RemoteSpooler {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            try {
                Stop-Service -Name "Spooler" -Force -ErrorAction Stop
                Get-ChildItem -Path "C:\Windows\System32\spool\PRINTERS\*" -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
                Start-Service -Name "Spooler" -ErrorAction Stop
                return "OK:Служба печати (Spooler) перезапущена."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        }
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка службы печати: {0}" -f $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = "Служба печати (Spooler) перезапущена." }
        }
    })
}

function Clear-RemoteTemp {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            try {
                Get-ChildItem -Path "C:\Windows\Temp\*" -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
                return "OK:Временные файлы C:\Windows\Temp очищены."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        }
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка очистки Temp: {0}" -f $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = "Временные файлы C:\Windows\Temp очищены." }
        }
    })
}

function Clear-RemoteDNS {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            try {
                Clear-DnsClientCache -ErrorAction Stop
                return "OK:Кэш DNS очищен."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        }
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка сброса DNS: {0}" -f $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = "Кэш DNS очищен." }
        }
    })
}

function Restart-RemotePC {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            try {
                Restart-Computer -Force -ErrorAction Stop
                return "OK:Команда перезагрузки отправлена."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        }
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка перезагрузки: {0}" -f $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = "Команда перезагрузки отправлена." }
        }
    })
}

function Invoke-RemoteCustomCommand {
    param(
        [string[]]$Session,
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Command = ""
    )
    $cmdText = if (-not [string]::IsNullOrWhiteSpace($Command)) {
        $Command.Trim()
    } else {
        ""
    }

    $cmdFile = "D:\HELPER\custom_cmd.txt"
    if ([string]::IsNullOrWhiteSpace($cmdText) -and (Test-Path -LiteralPath $cmdFile)) {
        try {
            $fromFile = [System.IO.File]::ReadAllText($cmdFile, [System.Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($fromFile)) {
                $cmdText = $fromFile.Trim()
            }
        } catch {}
    }

    if ([string]::IsNullOrWhiteSpace($cmdText)) {
        return @([PSCustomObject]@{
            PSComputerName = "General"
            Status         = "err"
            Output         = "Команда не задана (пустое значение)."
        })
    }

    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($cmdText) -PerComputerBlock {
        param($pcName, $argsArr)
        $rawCmd = [string]$argsArr[0]
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($execCmd)
            try {
                $res = Invoke-Expression $execCmd 2>&1
                return (($res | Out-String).Trim())
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($rawCmd)
        $joined = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join "`n").Trim()
        if ($joined -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = $matches[1] }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = $(if ($joined) { $joined } else { "Выполнено (пустой вывод)." }) }
        }
    })
}

function Get-RemoteSessions {
    param([string[]]$Session)
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $out = Invoke-RemoteScriptBlock $target -ScriptBlock {
            param($cName)
            $lines = query user 2>$null
            $rows = @()
            if ($lines) {
                foreach ($ln in ($lines | Select-Object -Skip 1)) {
                    $cleanLn = ($ln -replace '^\s*>', '').Trim()
                    if (-not $cleanLn) { continue }
                    $cols = $cleanLn -split '\s{2,}'
                    if ($cols.Count -ge 3) {
                        $rows += [PSCustomObject]@{
                            PC      = $cName
                            User    = $cols[0]
                            Session = $cols[1]
                            ID      = $cols[2]
                            State   = if ($cols.Count -ge 4) { $cols[3] } else { "" }
                        }
                    }
                }
            }
            $rows | ConvertTo-Json -Compress
        } -ArgumentList @($target)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Get-RemoteOpenPorts {
    param([string[]]$Session)
    $all = [System.Collections.Generic.List[object]]::new()
    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if (-not $target) { continue }
        $out = Invoke-RemoteScriptBlock $target -ScriptBlock {
            param($cName)
            Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
                Select-Object @{N="PC";E={$cName}}, LocalAddress, LocalPort, OwningProcess, @{N="Process";E={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}} |
                Sort-Object LocalPort |
                ConvertTo-Json -Compress
        } -ArgumentList @($target)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Get-RemoteEventLogs {
    param(
        [string[]]$Session,
        [string]$LogName = "System",
        [int]$MaxEvents = 30
    )
    $all = [System.Collections.Generic.List[object]]::new()
    $cleanLog = if ([string]::IsNullOrWhiteSpace($LogName)) { "System" } else { $LogName.Trim() }

    foreach ($pc in @($Session)) {
        $target = ([string]$pc).Trim()
        if ([string]::IsNullOrWhiteSpace($target)) { continue }

        $sb = {
            param($cName, $lName, $limit)
            $rows = @()
            try {
                $evts = Get-EventLog -LogName $lName -Newest $limit -ErrorAction Stop
                foreach ($e in @($evts)) {
                    $msg = if ($e.Message) { (($e.Message -replace '[\r\n\t]+', ' ') -replace '"', "'").Trim() } else { "" }
                    if ($msg.Length -gt 220) { $msg = $msg.Substring(0, 220) + "..." }
                    $rows += [PSCustomObject]@{
                        PC      = $cName
                        LogName = $lName
                        Time    = $e.TimeGenerated.ToString("yyyy-MM-dd HH:mm:ss")
                        Type    = $e.EntryType.ToString()
                        Id      = $e.EventID
                        Source  = [string]$e.Source
                        Message = $msg
                    }
                }
            } catch {
                try {
                    $wEvts = Get-WinEvent -LogName $lName -MaxEvents $limit -ErrorAction Stop
                    foreach ($w in @($wEvts)) {
                        $msg = if ($w.Message) { (($w.Message -replace '[\r\n\t]+', ' ') -replace '"', "'").Trim() } else { "" }
                        if ($msg.Length -gt 220) { $msg = $msg.Substring(0, 220) + "..." }
                        $rows += [PSCustomObject]@{
                            PC      = $cName
                            LogName = $lName
                            Time    = $w.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss")
                            Type    = [string]$w.LevelDisplayName
                            Id      = $w.Id
                            Source  = [string]$w.ProviderName
                            Message = $msg
                        }
                    }
                } catch {}
            }
            @($rows) | ConvertTo-Json -Compress
        }

        $out = Invoke-RemoteScriptBlock $target -ScriptBlock $sb -ArgumentList @($target, $cleanLog, $MaxEvents)
        $parsed = ConvertFrom-RemoteJsonText -Lines $out
        foreach ($row in @($parsed)) {
            if ($null -ne $row) { [void]$all.Add($row) }
        }
    }
    return @($all)
}

function Remove-RemoteItem {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$Path
    )
    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($Path) -PerComputerBlock {
        param($pcName, $argsArr)
        $targetPath = [string]$argsArr[0]
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($p)
            try {
                if (-not (Test-Path -LiteralPath $p)) {
                    return "ERR:Путь не найден: $p"
                }
                Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction Stop
                return "OK:Удалено: $p"
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        } -ArgumentList @($targetPath)
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = $matches[1] }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = ("Удалено: {0}" -f $targetPath) }
        }
    })
}

function Install-RemoteUpdates {
    param([string[]]$Session)
    return @(Invoke-ParallelRemote -ComputerNames $Session -PerComputerBlock {
        param($pcName)
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            try {
                UsoClient StartScan 2>$null | Out-Null
                UsoClient StartDownload 2>$null | Out-Null
                return "OK:Запущено сканирование и загрузка обновлений Windows."
            } catch {
                return ("ERR:{0}" -f $_.Exception.Message)
            }
        }
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^ERR:(.*)$") {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = ("Ошибка обновлений: {0}" -f $matches[1]) }
        } else {
            [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = "Запущено сканирование и загрузка обновлений Windows." }
        }
    })
}

function Find-RemoteFolder {
    param(
        [string[]]$Session,
        [Parameter(Mandatory = $true)]
        [string]$SearchQuery
    )
    return @(Invoke-ParallelRemote -ComputerNames $Session -ExtraArgs @($SearchQuery) -PerComputerBlock {
        param($pcName, $argsArr)
        $qVal = [string]$argsArr[0]
        $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
            param($queryStr)
            $found = Get-ChildItem -Path "C:\" -Directory -Filter "*$queryStr*" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
            if ($found) {
                return "FOUND:$found"
            }
            return "NOTFOUND"
        } -ArgumentList @($qVal)
        $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
        if ($line -match "^FOUND:(.*)$") {
            [PSCustomObject]@{ PC = $pcName; Status = "Found"; Path = $matches[1] }
        } else {
            [PSCustomObject]@{ PC = $pcName; Status = "NotFound"; Path = "" }
        }
    })
}