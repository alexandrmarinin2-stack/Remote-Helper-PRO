# UI.ps1
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic

if (-not ([System.Management.Automation.PSTypeName]'Win32.Win32').Type) {
    Add-Type -Name Win32 -Namespace Win32 -MemberDefinition @'
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@ -ErrorAction SilentlyContinue
}

if (-not ([System.Management.Automation.PSTypeName]'DarkTitleBar').Type) {
    Add-Type -Name DarkTitleBar -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
        public static void Apply(IntPtr hwnd) {
            int dark = 1;
            DwmSetWindowAttribute(hwnd, 20, ref dark, sizeof(int));
        }
'@ -ErrorAction SilentlyContinue
}

if (-not ([System.Management.Automation.PSTypeName]'DarkMenuRenderer').Type) {
    Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -Name DarkMenuRenderer -MemberDefinition @'
        using System.Drawing;
        using System.Windows.Forms;

        public class DarkColorTable : ProfessionalColorTable {
            public override Color ToolStripDropDownBackground { get { return Color.FromArgb(30, 30, 46); } }
            public override Color ImageMarginGradientBegin { get { return Color.FromArgb(30, 30, 46); } }
            public override Color ImageMarginGradientMiddle { get { return Color.FromArgb(30, 30, 46); } }
            public override Color ImageMarginGradientEnd { get { return Color.FromArgb(30, 30, 46); } }
            public override Color MenuBorder { get { return Color.FromArgb(88, 91, 112); } }
            public override Color MenuItemBorder { get { return Color.FromArgb(80, 137, 180, 250); } }
            public override Color MenuItemSelected { get { return Color.FromArgb(45, 137, 180, 250); } }
            public override Color MenuItemSelectedGradientBegin { get { return Color.FromArgb(45, 137, 180, 250); } }
            public override Color MenuItemSelectedGradientEnd { get { return Color.FromArgb(45, 137, 180, 250); } }
        }

        public class Renderer : ToolStripProfessionalRenderer {
            public Renderer() : base(new DarkColorTable()) {}

            protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) {
                using (var brush = new SolidBrush(Color.FromArgb(30, 30, 46))) {
                    e.Graphics.FillRectangle(brush, e.AffectedBounds);
                }
            }

            protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) {}

            protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e) {
                Rectangle rect = new Rectangle(Point.Empty, e.Item.Size);
                if (e.Item.Selected) {
                    using (var hoverBrush = new SolidBrush(Color.FromArgb(55, 137, 180, 250))) {
                        e.Graphics.FillRectangle(hoverBrush, rect);
                    }
                    using (var borderPen = new Pen(Color.FromArgb(120, 137, 180, 250), 1f)) {
                        e.Graphics.DrawRectangle(borderPen, 0, 0, rect.Width - 1, rect.Height - 1);
                    }
                } else {
                    using (var baseBrush = new SolidBrush(Color.FromArgb(30, 30, 46))) {
                        e.Graphics.FillRectangle(baseBrush, rect);
                    }
                }
            }

            protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) {
                Color fg = e.Item.Selected
                    ? Color.FromArgb(255, 255, 255)
                    : Color.FromArgb(205, 214, 244);

                TextFormatFlags flags =
                    TextFormatFlags.Left |
                    TextFormatFlags.VerticalCenter |
                    TextFormatFlags.SingleLine |
                    TextFormatFlags.NoPrefix;

                Rectangle textRect = new Rectangle(12, 0, e.Item.Width - 18, e.Item.Height);
                TextRenderer.DrawText(e.Graphics, e.Text, e.TextFont, textRect, fg, flags);
            }
        }
'@ -ErrorAction SilentlyContinue
}

function Show-MainForm {
    $consolePtr = [Win32.Win32]::GetConsoleWindow()
    if ($consolePtr -ne [IntPtr]::Zero) {
        [Win32.Win32]::ShowWindow($consolePtr, 0) | Out-Null
    }

    $bgColor = [System.Drawing.Color]::FromArgb(30, 30, 46)
    $panelColor = [System.Drawing.Color]::FromArgb(49, 50, 68)
    $textColor = [System.Drawing.Color]::FromArgb(205, 214, 244)
    $accentColor = [System.Drawing.Color]::FromArgb(137, 180, 250)
    $diagColor = [System.Drawing.Color]::FromArgb(137, 180, 250)
    $actionColor = [System.Drawing.Color]::FromArgb(166, 227, 161)
    $dangerColor = [System.Drawing.Color]::FromArgb(243, 139, 168)
    $darkText = [System.Drawing.Color]::FromArgb(17, 17, 27)
    $cShare = "C" + [char]36

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Remote Helper PRO (SMB Edition)"
    $form.Size = New-Object System.Drawing.Size(800, 720)
    $form.StartPosition = "CenterScreen"
    $form.BackColor = $bgColor
    $form.ForeColor = $textColor
    $form.FormBorderStyle = 'FixedSingle'
    $form.MaximizeBox = $false
    if (Test-Path "C:\Windows\System32\imageres.dll") {
        $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon("C:\Windows\System32\imageres.dll")
    }
    $form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)

    function Test-IsAdminRun {
        try {
            $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
            $p = New-Object System.Security.Principal.WindowsPrincipal($id)
            return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
        } catch {
            return $false
        }
    }

    # --- ВЕРХНЯЯ ПАНЕЛЬ ---
    $lblPC = New-Object System.Windows.Forms.Label
    $lblPC.Text = "Имя ПК:"
    $lblPC.Location = New-Object System.Drawing.Point(10, 15)
    $lblPC.Size = New-Object System.Drawing.Size(60, 20)
    $lblPC.ForeColor = $textColor
    $form.Controls.Add($lblPC)

    $txtPC = New-Object System.Windows.Forms.ComboBox
    $txtPC.Location = New-Object System.Drawing.Point(75, 12)
    $txtPC.Size = New-Object System.Drawing.Size(190, 25)
    $txtPC.BackColor = $panelColor
    $txtPC.ForeColor = $textColor
    $txtPC.FlatStyle = 'Flat'
    $txtPC.DropDownStyle = 'DropDown'
    $txtPC.AutoCompleteMode = 'SuggestAppend'
    $txtPC.AutoCompleteSource = 'ListItems'
    $txtPC.Add_Click({ $txtPC.DroppedDown = $true })
    $form.Controls.Add($txtPC)

    $btnConnect = New-Object System.Windows.Forms.Button
    $btnConnect.Text = "Подключить"
    $btnConnect.Location = New-Object System.Drawing.Point(275, 10)
    $btnConnect.Size = New-Object System.Drawing.Size(100, 28)
    $btnConnect.BackColor = $panelColor
    $btnConnect.ForeColor = [System.Drawing.Color]::FromArgb(166, 227, 161)
    $btnConnect.FlatStyle = 'Flat'
    $btnConnect.TabStop = $false
    $form.Controls.Add($btnConnect)

    $txtPC.Add_KeyDown({
        if ($_.KeyCode -eq 'Enter') {
            $_.SuppressKeyPress = $true
            $btnConnect.PerformClick()
        }
    })

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = "Статус: Отключено"
    $lblStatus.Location = New-Object System.Drawing.Point(385, 14)
    $lblStatus.Size = New-Object System.Drawing.Size(260, 22)
    $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(243, 139, 168)
    $lblStatus.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $form.Controls.Add($lblStatus)

    $progressPanel = New-Object System.Windows.Forms.Panel
    $progressPanel.Location = New-Object System.Drawing.Point(652, 15)
    $progressPanel.Size = New-Object System.Drawing.Size(118, 16)
    $progressPanel.BackColor = $panelColor
    $progressPanel.Visible = $false
    $progressPanel.GetType().GetProperty("DoubleBuffered", [System.Reflection.BindingFlags]"Instance,NonPublic").SetValue($progressPanel, $true, $null)
    $form.Controls.Add($progressPanel)

    $script:BarPos = -36
    $progressPanel.Add_Paint({
        param($s, $e)
        $g = $e.Graphics
        $g.Clear($panelColor)

        $borderPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(88, 91, 112), 1)
        $barBrush = New-Object System.Drawing.SolidBrush($accentColor)
        try {
            $g.DrawRectangle($borderPen, 0, 0, $s.Width - 1, $s.Height - 1)
            $g.FillRectangle($barBrush, [int]$script:BarPos, 2, 36, $s.Height - 4)
        } finally {
            $borderPen.Dispose()
            $barBrush.Dispose()
        }
    })

    $line = New-Object System.Windows.Forms.Label
    $line.BorderStyle = [System.Windows.Forms.BorderStyle]::Fixed3D
    $line.Location = New-Object System.Drawing.Point(10, 45)
    $line.Size = New-Object System.Drawing.Size(765, 2)
    $form.Controls.Add($line)

    # --- ВКЛАДКИ ---
    $tabControl = New-Object System.Windows.Forms.TabControl
    $tabControl.Location = New-Object System.Drawing.Point(10, 55)
    $tabControl.Size = New-Object System.Drawing.Size(765, 220)
    $tabControl.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)

    $tabMain = New-Object System.Windows.Forms.TabPage
    $tabMain.Text = "Базовые действия"
    $tabMain.BackColor = $bgColor
    $tabControl.Controls.Add($tabMain)

    function New-ActionBtn {
        param(
            [System.Windows.Forms.Control]$Parent,
            [string]$Text,
            [int]$X,
            [int]$Y,
            [int]$W,
            [int]$H,
            [System.Drawing.Color]$BackColor,
            [System.Drawing.Color]$ForeColor = $darkText
        )
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Text
        $b.Location = New-Object System.Drawing.Point($X, $Y)
        $b.Size = New-Object System.Drawing.Size($W, $H)
        $b.BackColor = $BackColor
        $b.ForeColor = $ForeColor
        $b.FlatStyle = 'Flat'
        $b.Enabled = $false
        $Parent.Controls.Add($b)
        return $b
    }

    $btnSysInfo = New-ActionBtn $tabMain "Инфо о ПК" 10 15 140 30 $diagColor
    $btnDiskSpace = New-ActionBtn $tabMain "Место на диске" 160 15 140 30 $diagColor
    $btnSearchApps = New-ActionBtn $tabMain "Поиск программ" 310 15 140 30 $diagColor
    $btnRunCmd = New-ActionBtn $tabMain "Выполнить команду" 460 15 140 30 $diagColor
    $btnDiagnostics = New-ActionBtn $tabMain "🔧 Диагностика" 610 15 140 30 $dangerColor

    $btnClearTemp = New-ActionBtn $tabMain "Очистить Temp" 10 55 140 30 $actionColor
    $btnFixSpooler = New-ActionBtn $tabMain "Починить печать" 160 55 140 30 $actionColor
    $btnUpdates = New-ActionBtn $tabMain "Обновления Win" 310 55 140 30 $actionColor
    $btnReboot = New-ActionBtn $tabMain "Перезагрузка" 460 55 140 30 $dangerColor

    $btnProcesses = New-ActionBtn $tabMain "Процессы" 10 95 140 30 $diagColor
    $btnEventLogs = New-ActionBtn $tabMain "Журналы Windows" 160 95 140 30 $diagColor
    $btnMassSearch = New-ActionBtn $tabMain "Массовый поиск" 310 95 140 30 $diagColor

    $tabAdv = New-Object System.Windows.Forms.TabPage
    $tabAdv.Text = "Продвинутые инструменты"
    $tabAdv.BackColor = $bgColor
    $tabControl.Controls.Add($tabAdv)

    $btnUsers = New-ActionBtn $tabAdv "Кто в системе?" 10 15 140 30 $diagColor
    $btnServices = New-ActionBtn $tabAdv "Службы" 160 15 140 30 $diagColor
    $btnFlushDNS = New-ActionBtn $tabAdv "Сбросить DNS" 310 15 140 30 $actionColor
    $btnOpenPorts = New-ActionBtn $tabAdv "Открытые порты" 460 15 140 30 $diagColor

    $lblDelete = New-Object System.Windows.Forms.Label
    $lblDelete.Text = "Путь для удаления:"
    $lblDelete.Location = New-Object System.Drawing.Point(10, 65)
    $lblDelete.Size = New-Object System.Drawing.Size(130, 20)
    $lblDelete.ForeColor = $textColor
    $tabAdv.Controls.Add($lblDelete)

    $txtDeletePath = New-Object System.Windows.Forms.TextBox
    $txtDeletePath.Location = New-Object System.Drawing.Point(145, 62)
    $txtDeletePath.Size = New-Object System.Drawing.Size(300, 25)
    $txtDeletePath.BackColor = $panelColor
    $txtDeletePath.ForeColor = $textColor
    $tabAdv.Controls.Add($txtDeletePath)

    $btnDeletePath = New-ActionBtn $tabAdv "Удалить" 455 60 125 30 $dangerColor

    $form.Controls.Add($tabControl)

    # --- ОКНО ЛОГА (RICH TEXT BOX) ---
    $global:txtLog = New-Object System.Windows.Forms.RichTextBox
    $global:txtLog.Location = New-Object System.Drawing.Point(10, 285)
    $global:txtLog.Size = New-Object System.Drawing.Size(765, 245)
    $global:txtLog.ReadOnly = $true
    $global:txtLog.DetectUrls = $false
    $global:txtLog.BackColor = [System.Drawing.Color]::FromArgb(17, 17, 27)
    $global:txtLog.ForeColor = $textColor
    $global:txtLog.Font = New-Object System.Drawing.Font("Consolas", 10)
    $form.Controls.Add($global:txtLog)

    # --- УСТАНОВЩИК ---
    $lblInstall = New-Object System.Windows.Forms.Label
    $lblInstall.Text = "Установщик:"
    $lblInstall.Location = New-Object System.Drawing.Point(10, 545)
    $lblInstall.Size = New-Object System.Drawing.Size(85, 20)
    $lblInstall.ForeColor = $textColor
    $form.Controls.Add($lblInstall)

    $cmbInstallers = New-Object System.Windows.Forms.ComboBox
    $cmbInstallers.Location = New-Object System.Drawing.Point(95, 542)
    $cmbInstallers.Size = New-Object System.Drawing.Size(330, 25)
    $cmbInstallers.BackColor = $panelColor
    $cmbInstallers.ForeColor = $textColor
    $cmbInstallers.FlatStyle = 'Flat'
    $cmbInstallers.DropDownStyle = 'DropDownList'
    $form.Controls.Add($cmbInstallers)

    $lblArgs = New-Object System.Windows.Forms.Label
    $lblArgs.Text = "Ключи:"
    $lblArgs.Location = New-Object System.Drawing.Point(435, 545)
    $lblArgs.Size = New-Object System.Drawing.Size(50, 20)
    $lblArgs.ForeColor = $textColor
    $form.Controls.Add($lblArgs)

    $txtArgs = New-Object System.Windows.Forms.TextBox
    $txtArgs.Location = New-Object System.Drawing.Point(485, 542)
    $txtArgs.Size = New-Object System.Drawing.Size(120, 25)
    $txtArgs.BackColor = $panelColor
    $txtArgs.ForeColor = $textColor
    $form.Controls.Add($txtArgs)

    $btnInstall = New-ActionBtn $form "Установить" 615 538 140 30 $actionColor

    $installMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $installMenu.Renderer = New-Object DarkMenuRenderer+Renderer
    $installMenu.BackColor = $bgColor
    $installMenu.ForeColor = $textColor
    $installMenu.ShowImageMargin = $false
    $installMenu.AutoSize = $true
    $installMenu.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Regular)

    $miCopyOnly = New-Object System.Windows.Forms.ToolStripMenuItem "Просто скопировать"
    $miCopyOnly.BackColor = $bgColor
    $miCopyOnly.ForeColor = $textColor
    $miCopyOnly.AutoSize = $true

    $miCopyAndInstall = New-Object System.Windows.Forms.ToolStripMenuItem "Скопировать и установить"
    $miCopyAndInstall.BackColor = $bgColor
    $miCopyAndInstall.ForeColor = $textColor
    $miCopyAndInstall.AutoSize = $true

    [void]$installMenu.Items.Add($miCopyOnly)
    [void]$installMenu.Items.Add($miCopyAndInstall)

    $btnOpenInstallers = New-Object System.Windows.Forms.Button
    $btnOpenInstallers.Text = "Папка"
    $btnOpenInstallers.Location = New-Object System.Drawing.Point(10, 580)
    $btnOpenInstallers.Size = New-Object System.Drawing.Size(100, 30)
    $btnOpenInstallers.BackColor = $panelColor
    $btnOpenInstallers.ForeColor = $textColor
    $btnOpenInstallers.FlatStyle = 'Flat'
    $form.Controls.Add($btnOpenInstallers)

    $btnRefreshList = New-Object System.Windows.Forms.Button
    $btnRefreshList.Text = "🔄"
    $btnRefreshList.Location = New-Object System.Drawing.Point(120, 580)
    $btnRefreshList.Size = New-Object System.Drawing.Size(100, 30)
    $btnRefreshList.BackColor = $panelColor
    $btnRefreshList.ForeColor = $textColor
    $btnRefreshList.FlatStyle = 'Flat'
    $btnRefreshList.Font = New-Object System.Drawing.Font("Segoe UI Emoji", 12, [System.Drawing.FontStyle]::Bold)
    $form.Controls.Add($btnRefreshList)

    $btnClear = New-Object System.Windows.Forms.Button
    $btnClear.Text = "Очистить лог"
    $btnClear.Location = New-Object System.Drawing.Point(10, 620)
    $btnClear.Size = New-Object System.Drawing.Size(100, 25)
    $btnClear.BackColor = $panelColor
    $btnClear.ForeColor = $dangerColor
    $btnClear.FlatStyle = 'Flat'
    $form.Controls.Add($btnClear)

    $btnOpenLogs = New-Object System.Windows.Forms.Button
    $btnOpenLogs.Text = "Открыть логи"
    $btnOpenLogs.Location = New-Object System.Drawing.Point(120, 620)
    $btnOpenLogs.Size = New-Object System.Drawing.Size(100, 25)
    $btnOpenLogs.BackColor = $panelColor
    $btnOpenLogs.ForeColor = $diagColor
    $btnOpenLogs.FlatStyle = 'Flat'
    $form.Controls.Add($btnOpenLogs)

    $allActionButtons = @(
        $btnSysInfo, $btnDiskSpace, $btnSearchApps, $btnRunCmd, $btnDiagnostics,
        $btnClearTemp, $btnFixSpooler, $btnUpdates, $btnReboot, $btnProcesses,
        $btnEventLogs, $btnMassSearch, $btnUsers, $btnServices, $btnFlushDNS,
        $btnOpenPorts, $btnDeletePath, $btnInstall
    )

    $script:ActiveJob = $null
    $script:CurrentLogName = "System"

    function Set-StatusBanner {
        param(
            [string]$Text,
            [System.Drawing.Color]$Color
        )
        $lblStatus.Text = $Text
        $lblStatus.ForeColor = $Color
    }

    function Get-CleanSessionTargets {
        if (-not $global:PSSession) { return @() }
        $list = @()
        foreach ($item in @($global:PSSession)) {
            if ($null -eq $item) { continue }
            $s = [string]$item
            if (-not [string]::IsNullOrWhiteSpace($s) -and $s -notmatch '^System\.Object\[\]$') {
                $list += $s.Trim()
            }
        }
        return $list
    }

    function Set-ControlsBusy {
        param([bool]$Busy)
        $btnConnect.Enabled = (-not $Busy)
        if ($Busy) {
            $script:BarPos = -36
            $progressPanel.Visible = $true
            $progressPanel.BringToFront()
            $progressPanel.Invalidate()
        } else {
            $progressPanel.Visible = $false
            $script:BarPos = -36
        }
        foreach ($b in $allActionButtons) {
            if ($Busy) {
                $b.Enabled = $false
            } else {
                $b.Enabled = ((Get-CleanSessionTargets).Count -gt 0)
            }
        }
    }

    function Sync-KeysForSelectedInstaller {
        if ($null -eq $cmbInstallers.SelectedItem) { return }
        $name = $cmbInstallers.SelectedItem.ToString()
        if ($name -match "не найдены") {
            $txtArgs.Text = ""
            return
        }
        if ($global:InstallerKeys.ContainsKey($name) -and -not [string]::IsNullOrWhiteSpace($global:InstallerKeys[$name])) {
            $txtArgs.Text = $global:InstallerKeys[$name]
        } else {
            $ext = [System.IO.Path]::GetExtension($name).ToLower()
            $txtArgs.Text = if ($ext -eq ".msi") { "/qn /norestart" } else { "/S" }
        }
    }

    function Refresh-InstallerList {
        $cmbInstallers.Items.Clear()
        if (-not (Test-Path -LiteralPath $global:InstallerDir)) {
            New-Item -ItemType Directory -Path $global:InstallerDir -Force | Out-Null
        }
        $files = Get-ChildItem -Path $global:InstallerDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -match '^\.(msi|exe)$' }
        if ($files.Count -gt 0) {
            foreach ($file in $files) {
                [void]$cmbInstallers.Items.Add($file.Name)
            }
            $cmbInstallers.SelectedIndex = 0
        } else {
            [void]$cmbInstallers.Items.Add("-- Установщики не найдены --")
            $cmbInstallers.SelectedIndex = 0
        }
        Sync-KeysForSelectedInstaller
    }

    $cmbInstallers.Add_SelectedIndexChanged({ Sync-KeysForSelectedInstaller })

    function Write-RemoteResult {
        param($ResultObject)
        if ($null -eq $ResultObject) { return }

        $pc = [string]$ResultObject.PSComputerName
        if ([string]::IsNullOrWhiteSpace($pc) -or $pc -match '^System\.Object\[\]$') { $pc = "General" }
        $text = [string]$ResultObject.Output
        $status = $ResultObject.Status

        if (-not [string]::IsNullOrWhiteSpace($text)) {
            if ($status -eq "ok") {
                Write-SuccessLog -LogBox $global:txtLog -Message $text -TargetPC $pc
                return
            } elseif ($status -eq "err") {
                Write-ErrorLog -LogBox $global:txtLog -Message $text -TargetPC $pc
                return
            }
        }

        Write-RemoteOutput -PC $pc -Output $text
    }

    function Write-RemoteOutput {
        param($PC, $Output)
        if (-not $Output) { return }
        $pcName = [string]$PC
        if ([string]::IsNullOrWhiteSpace($pcName) -or $pcName -match '^System\.Object\[\]$') { $pcName = "General" }
        $lines = $Output -split "`r`n|`n|`r"
        foreach ($line in $lines) {
            $trimmed = $line.Trim()
            if (-not $trimmed -or $trimmed -match '^System\.Object\[\]$') { continue }
            if ($trimmed -match "^#<\s*CLIXML" -or $trimmed -match "^<Objs\b" -or $trimmed -eq "System.Management.Automation.RemoteException") {
                continue
            }
            if ($trimmed -match "Ошибка|Error|Exception|Failed|Не найдено|NotFound|Отказано|Access|Неверное") {
                Write-ErrorLog -LogBox $global:txtLog -Message $trimmed -TargetPC $pcName
            } elseif ($trimmed -match "Успешно|Success|Найдено|Found|OK|Код установки: 0|очищен|перезапущена|завершен|отправлена") {
                Write-SuccessLog -LogBox $global:txtLog -Message $trimmed -TargetPC $pcName
            } elseif ($trimmed -match "Копирование|Запуск установки|Подключение") {
                Write-StepLog -LogBox $global:txtLog -Message $trimmed -TargetPC $pcName
            } else {
                Write-UILog -LogBox $global:txtLog -Message $trimmed -TargetPC $pcName -Color ([System.Drawing.Color]::White)
            }
        }
    }

    # --- НЕБЛОКИРУЮЩИЙ ЗАПУСК В ФОНОВОМ RUNSPACE ---
    $pollTimer = New-Object System.Windows.Forms.Timer
    $pollTimer.Interval = 50

    $pollTimer.Add_Tick({
        $job = $script:ActiveJob
        if ($null -eq $job) {
            $pollTimer.Stop()
            return
        }

        if ($progressPanel.Visible) {
            $script:BarPos += 8
            if ($script:BarPos -gt $progressPanel.Width) {
                $script:BarPos = -36
            }
            $progressPanel.Invalidate()
        }

        if (-not $job.Handle.IsCompleted) {
            return
        }

        $pollTimer.Stop()
        $script:ActiveJob = $null

        $bgData = $null
        $bgError = $null
        try {
            $bgData = $job.PS.EndInvoke($job.Handle)
            if ($job.PS.Streams.Error.Count -gt 0) {
                $bgError = ($job.PS.Streams.Error | ForEach-Object { $_.ToString() }) -join "; "
            }
        } catch {
            $bgError = $_.Exception.Message
        } finally {
            $job.PS.Dispose()
            $job.RS.Close()
            $job.RS.Dispose()
        }

        Set-ControlsBusy -Busy $false

        $targetsNow = @(Get-CleanSessionTargets)
        if ($targetsNow.Count -gt 0) {
            Set-StatusBanner -Text ("Статус: Подключено ({0})" -f $targetsNow.Count) -Color $actionColor
        } else {
            Set-StatusBanner -Text "Статус: Отключено" -Color $dangerColor
        }

        if ($bgError) {
            Write-ErrorLog -LogBox $global:txtLog -Message ("Ошибка: {0}" -f $bgError) -TargetPC "General"
        }

        if ($null -ne $job.OnComplete) {
            try {
                & $job.OnComplete $bgData
            } catch {
                Write-ErrorLog -LogBox $global:txtLog -Message ("Ошибка обработки результата: {0}" -f $_.Exception.Message) -TargetPC "General"
            }
        }
    })

    function Start-BackgroundAction {
        param(
            [string]$CommandTitle,
            [hashtable]$ArgsMap,
            [ScriptBlock]$WorkerBlock,
            [ScriptBlock]$OnComplete
        )
        if ($null -ne $script:ActiveJob) {
            Write-StepLog -LogBox $global:txtLog -Message "Дождитесь завершения текущей задачи." -TargetPC "General"
            return
        }

        if (-not [string]::IsNullOrWhiteSpace($CommandTitle)) {
            $activeTargets = @(Get-CleanSessionTargets)
            $targetsLabel = if ($activeTargets.Count -gt 0) { ($activeTargets -join ", ") } else { "General" }
            Write-CommandHeader -LogBox $global:txtLog -CommandTitle $CommandTitle -TargetPC $targetsLabel
            Set-StatusBanner -Text ("Выполнение: {0}" -f $CommandTitle) -Color ([System.Drawing.Color]::Orange)
        }

        Set-ControlsBusy -Busy $true

        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $rs.Open()

        $helperFuncs = @(
            "Test-IsLocalAdmin", "Ensure-PsExec", "Test-TcpPort", "Mount-RemoteShare",
            "Connect-ToRemotePC", "Disconnect-RemotePC", "Invoke-RemoteScriptBlock",
            "Remove-PsExecNoiseFromText", "Get-CleanRemoteLines",
            "ConvertFrom-RemoteJsonText", "Invoke-ParallelRemote",
            "Copy-RemoteInstaller", "Get-RemoteSystemInfo", "Get-RemoteDiskSpace",
            "Get-RemoteInstalledApps", "Get-RemoteProcesses", "Get-RemoteServices",
            "Get-RemoteOpenPorts", "Get-RemoteSessions", "Get-RemoteEventLogs",
            "Install-RemoteMsi", "Install-RemoteExe", "Restart-RemoteService",
            "Stop-RemoteProcess", "Clear-RemoteTemp", "Restart-RemoteSpooler",
            "Restart-RemotePC", "Invoke-RemoteCustomCommand", "Clear-RemoteDNS",
            "Remove-RemoteItem", "Install-RemoteUpdates", "Find-RemoteFolder"
        )
        $funcMap = @{}
        foreach ($fn in $helperFuncs) {
            $cmdInfo = Get-Command -Name $fn -CommandType Function -ErrorAction SilentlyContinue
            if ($cmdInfo -and $cmdInfo.ScriptBlock) {
                $funcMap[$fn] = $cmdInfo.ScriptBlock.ToString()
            }
        }

        $scriptDirCandidate = ""
        if ($global:PSScriptRoot) {
            $scriptDirCandidate = [string]$global:PSScriptRoot
        } elseif ($PSScriptRoot) {
            $scriptDirCandidate = [string]$PSScriptRoot
        } elseif ($global:InstallerDir) {
            $scriptDirCandidate = Split-Path -Path ([string]$global:InstallerDir) -Parent
        }

        $customCmdCandidate = if ($ArgsMap -and $ArgsMap.ContainsKey("Cmd")) { [string]$ArgsMap["Cmd"] } else { "" }

        $rs.SessionStateProxy.SetVariable("FunctionMap", $funcMap)
        $rs.SessionStateProxy.SetVariable("ArgsMap", $(if ($ArgsMap) { $ArgsMap } else { @{} }))
        $rs.SessionStateProxy.SetVariable("customCmdVar", $customCmdCandidate)
        $rs.SessionStateProxy.SetVariable("cShareVar", $cShare)
        $rs.SessionStateProxy.SetVariable("psSessionVar", @($global:PSSession))
        $rs.SessionStateProxy.SetVariable("scriptDirVar", $scriptDirCandidate)
        $rs.SessionStateProxy.SetVariable("psExecPathVar", [string]$global:PsExecPath)

        $initPrelude = @'
foreach ($kv in $FunctionMap.GetEnumerator()) {
    if ($kv.Key -and $kv.Value) {
        $sb = [ScriptBlock]::Create([string]$kv.Value)
        Set-Item -Path ("Function:\global:" + $kv.Key) -Value $sb
    }
}
if ($psExecPathVar) {
    $global:PsExecPath = $psExecPathVar
    $PsExecPath = $psExecPathVar
}
if (-not (Get-Command -Name "Connect-ToRemotePC" -CommandType Function -ErrorAction SilentlyContinue)) {
    if ($scriptDirVar -and (Test-Path -LiteralPath $scriptDirVar)) {
        foreach ($f in @(Get-ChildItem -Path $scriptDirVar -Filter "*.ps1" -ErrorAction SilentlyContinue)) {
            if ($f.Name -notin @("UI.ps1", "Actions.ps1")) {
                try { . $f.FullName } catch {}
            }
        }
    }
}
$global:PSSession = $psSessionVar
'@

        $ps = [System.Management.Automation.PowerShell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript($initPrelude + "`n" + $WorkerBlock.ToString())

        $script:ActiveJob = [PSCustomObject]@{
            PS         = $ps
            RS         = $rs
            Handle     = $ps.BeginInvoke()
            OnComplete = $OnComplete
        }
        $pollTimer.Start()
    }

    function Get-ValidatedInstallerSelection {
        $targets = @(Get-CleanSessionTargets)
        if ($targets.Count -eq 0) {
            Write-ErrorLog -LogBox $global:txtLog -Message "Сначала подключитесь к ПК." -TargetPC "General"
            return $null
        }
        if ($null -eq $cmbInstallers.SelectedItem) { return $null }
        $selectedItem = $cmbInstallers.SelectedItem.ToString()
        if ($selectedItem -match "не найдены") {
            Write-StepLog -LogBox $global:txtLog -Message ("Положите .msi или .exe файл в папку: {0}" -f $global:InstallerDir) -TargetPC "General"
            return $null
        }

        $filePath = Join-Path $global:InstallerDir $selectedItem
        if (-not (Test-Path -LiteralPath $filePath)) {
            Write-ErrorLog -LogBox $global:txtLog -Message ("Файл не найден: {0}" -f $filePath) -TargetPC "General"
            return $null
        }

        $extension = [System.IO.Path]::GetExtension($filePath).ToLower()
        $silentArgs = $txtArgs.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($silentArgs)) {
            $silentArgs = if ($extension -eq ".msi") { "/qn /norestart" } else { "/S" }
            $txtArgs.Text = $silentArgs
        }

        $global:InstallerKeys[$selectedItem] = $silentArgs
        Save-InstallerKeys

        return [PSCustomObject]@{
            Targets      = $targets
            SelectedItem = $selectedItem
            FilePath     = $filePath
            Extension    = $extension
            SilentArgs   = $silentArgs
        }
    }

    # --- ОБРАБОТЧИКИ ---
    $btnConnect.Add_Click({
        $rawPCs = $txtPC.Text.Trim()
        if (-not $rawPCs) { return }
        Add-PCHistory -PCString $rawPCs
        $txtPC.Items.Clear()
        if ($global:PCHistory.Count -gt 0) {
            $txtPC.Items.AddRange($global:PCHistory)
            $txtPC.Text = $global:PCHistory[0]
        }
        $pcList = @($rawPCs -split '[, ]+' | Where-Object { $_ -ne "" })
        $pcListLabel = ($pcList -join ", ")

        Start-BackgroundAction -CommandTitle ("Подключение к ПК ({0})" -f $pcListLabel) -ArgsMap @{ PCs = $pcList } -WorkerBlock {
            $steps = [System.Collections.Generic.List[object]]::new()
            $stepHook = {
                param($kind, $pcName, $msg)
                $steps.Add([PSCustomObject]@{
                    Type   = "step"
                    Kind   = $kind
                    PC     = $pcName
                    Output = $msg
                })
            }
            try {
                $connected = @(Connect-ToRemotePC -TargetPCs $ArgsMap.PCs -OnStep $stepHook)
                foreach ($c in @($connected)) {
                    $s = [string]$c
                    if ($s -and ($s -notmatch '^System\.Object\[\]$')) {
                        $steps.Add([PSCustomObject]@{
                            Type   = "pc"
                            Output = $s.Trim()
                        })
                    }
                }
            } catch {
                $steps.Add([PSCustomObject]@{
                    Type   = "err"
                    Output = $_.Exception.Message
                })
            }
            return @($steps)
        } -OnComplete {
            param($data)
            $cleanTargets = @()
            $errMsg = $null
            foreach ($item in @($data)) {
                if ($null -eq $item) { continue }
                if ($item.Type -eq "step") {
                    if ($item.Kind -eq "ok") {
                        Write-SuccessLog -LogBox $global:txtLog -Message $item.Output -TargetPC $item.PC
                    } elseif ($item.Kind -eq "err") {
                        Write-ErrorLog -LogBox $global:txtLog -Message $item.Output -TargetPC $item.PC
                    } else {
                        Write-StepLog -LogBox $global:txtLog -Message $item.Output -TargetPC $item.PC
                    }
                } elseif ($item.Type -eq "pc") {
                    $cleanTargets += [string]$item.Output
                } elseif ($item.Type -eq "err") {
                    $errMsg = [string]$item.Output
                }
            }

            if ($cleanTargets.Count -gt 0) {
                $global:PSSession = $cleanTargets
                Set-StatusBanner -Text ("Статус: Подключено ({0})" -f $cleanTargets.Count) -Color $actionColor
                foreach ($b in $allActionButtons) { $b.Enabled = $true }
                $admState = if (Test-IsAdminRun) { "запущено под администратором (ДА)" } else { "запущено БЕЗ прав администратора (НЕТ)" }
                Write-SuccessLog -LogBox $global:txtLog -Message ("Подключение установлено: {0} | Сессия {1}" -f ($cleanTargets -join ", "), $admState) -TargetPC "General"
            } else {
                $global:PSSession = @()
                Set-StatusBanner -Text "Статус: Ошибка" -Color $dangerColor
                $detail = if ($errMsg) { $errMsg } else { "Не удалось подключиться ни к одному ПК." }
                Write-ErrorLog -LogBox $global:txtLog -Message $detail -TargetPC "General"
                foreach ($b in $allActionButtons) { $b.Enabled = $false }
            }
        }
    })

    $miCopyOnly.Add_Click({
        $ctx = Get-ValidatedInstallerSelection
        if ($null -eq $ctx) { return }
        Start-BackgroundAction -CommandTitle ("Копирование {0} в C:\Windows\Temp" -f $ctx.SelectedItem) -ArgsMap @{ Targets = $ctx.Targets; FilePath = $ctx.FilePath } -WorkerBlock {
            Copy-RemoteInstaller -Session $ArgsMap.Targets -FilePath $ArgsMap.FilePath
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $miCopyAndInstall.Add_Click({
        $ctx = Get-ValidatedInstallerSelection
        if ($null -eq $ctx) { return }
        Start-BackgroundAction -CommandTitle ("Установка {0} (Ключи: {1})" -f $ctx.SelectedItem, $ctx.SilentArgs) -ArgsMap @{ Targets = $ctx.Targets; FilePath = $ctx.FilePath; Args = $ctx.SilentArgs; Ext = $ctx.Extension } -WorkerBlock {
            if ($ArgsMap.Ext -eq ".msi") {
                Install-RemoteMsi -Session $ArgsMap.Targets -FilePath $ArgsMap.FilePath -Arguments $ArgsMap.Args
            } else {
                Install-RemoteExe -Session $ArgsMap.Targets -FilePath $ArgsMap.FilePath -Arguments $ArgsMap.Args
            }
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnInstall.Add_Click({
        if ($btnInstall.Enabled) {
            $installMenu.Show($btnInstall, (New-Object System.Drawing.Point(0, $btnInstall.Height)))
        }
    })

    $btnDiagnostics.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        if ($targets.Count -eq 0) { return }
        $pc = $targets[0]
        Start-BackgroundAction -CommandTitle ("Диагностика узла {0}" -f $pc) -ArgsMap @{ PC = $pc; Share = $cShare } -WorkerBlock {
            $targetPc = $ArgsMap.PC
            $sh = $ArgsMap.Share
            $steps = @()

            if (Test-Connection -ComputerName $targetPc -Count 1 -Quiet) {
                $steps += [PSCustomObject]@{ Kind = "ok"; Msg = "Шаг 1 (ICMP): Пинг прошёл успешно." }
            } else {
                $steps += [PSCustomObject]@{ Kind = "step"; Msg = "Шаг 1 (ICMP): Пинг не прошёл (возможна блокировка ICMP)." }
            }

            $sharePath = "\\{0}\{1}" -f $targetPc, $sh
            $netUseResult = cmd.exe /c ("net use {0} 2>&1" -f $sharePath)
            if ($netUseResult -match "Команда выполнена успешно|The command completed successfully|Уже есть|already exists") {
                $steps += [PSCustomObject]@{ Kind = "ok"; Msg = ("Шаг 2 (SMB): Доступ к {0} подтверждён." -f $sharePath) }
                $out = Invoke-RemoteScriptBlock $targetPc -ScriptBlock { whoami }
                $who = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join ' ').Trim()
                if ($who) {
                    $steps += [PSCustomObject]@{ Kind = "ok"; Msg = ("Шаг 3 (PsExec): Удалённый процесс активен от имени: {0}" -f $who) }
                } else {
                    $steps += [PSCustomObject]@{ Kind = "err"; Msg = "Шаг 3 (PsExec): PsExec не вернул ответ." }
                }
            } else {
                $steps += [PSCustomObject]@{ Kind = "err"; Msg = ("Шаг 2 (SMB): Нет доступа к {0}: {1}" -f $sh, ($netUseResult -join " ")) }
            }
            return $steps
        } -OnComplete {
            param($data)
            foreach ($s in @($data)) {
                if ($s.Kind -eq "ok") {
                    Write-SuccessLog -LogBox $global:txtLog -Message $s.Msg -TargetPC $pc
                } elseif ($s.Kind -eq "err") {
                    Write-ErrorLog -LogBox $global:txtLog -Message $s.Msg -TargetPC $pc
                } else {
                    Write-StepLog -LogBox $global:txtLog -Message $s.Msg -TargetPC $pc
                }
            }
        }
    })

    $btnSysInfo.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Инфо о ПК" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteSystemInfo -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-SuccessLog -LogBox $global:txtLog -Message $r.Info -TargetPC $r.PSComputerName }
        }
    })

    $btnDiskSpace.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Место на диске" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteDiskSpace -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-SuccessLog -LogBox $global:txtLog -Message $r.Output -TargetPC $r.PSComputerName }
        }
    })

    $btnClearTemp.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Очистка Temp" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Clear-RemoteTemp -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnFixSpooler.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Перезапуск службы печати" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Restart-RemoteSpooler -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnUpdates.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Проверка обновлений Windows" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Install-RemoteUpdates -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnReboot.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        if ([System.Windows.Forms.MessageBox]::Show("Перезагрузить выбранные ПК?", "Подтверждение", "YesNo", "Warning") -eq "Yes") {
            Start-BackgroundAction -CommandTitle "Перезагрузка ПК" -ArgsMap @{ Targets = $targets } -WorkerBlock {
                Restart-RemotePC -Session $ArgsMap.Targets
            } -OnComplete {
                param($data)
                foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
            }
        }
    })

    $btnRunCmd.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        if ($targets.Count -eq 0) { return }

        $cmd = [Microsoft.VisualBasic.Interaction]::InputBox("Введите команду:", "Выполнить команду", "quser")
        if ([string]::IsNullOrWhiteSpace($cmd)) { return }
        $cmdClean = $cmd.Trim()

        $cmdFile = "D:\HELPER\custom_cmd.txt"
        [System.IO.File]::WriteAllText($cmdFile, $cmdClean, [System.Text.Encoding]::UTF8)

        Start-BackgroundAction -CommandTitle ("Команда: {0}" -f $cmdClean) -ArgsMap @{ Targets = $targets; Cmd = $cmdClean } -WorkerBlock {
            Invoke-RemoteCustomCommand -Session $ArgsMap.Targets -Command ([string]$ArgsMap.Cmd)
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnFlushDNS.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Сброс кэша DNS" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Clear-RemoteDNS -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
        }
    })

    $btnMassSearch.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        $q = [Microsoft.VisualBasic.Interaction]::InputBox("Введите имя папки для поиска:", "Массовый поиск", "")
        if ($q) {
            Start-BackgroundAction -CommandTitle ("Поиск папки: {0}" -f $q) -ArgsMap @{ Targets = $targets; Q = $q } -WorkerBlock {
                Find-RemoteFolder -Session $ArgsMap.Targets -SearchQuery $ArgsMap.Q
            } -OnComplete {
                param($data)
                foreach ($r in @($data)) {
                    if ($r.Status -eq "Found") {
                        Write-SuccessLog -LogBox $global:txtLog -Message ("Найдено: {0}" -f $r.Path) -TargetPC $r.PC
                    } else {
                        Write-ErrorLog -LogBox $global:txtLog -Message ("Не найдено: {0}" -f $q) -TargetPC $r.PC
                    }
                }
            }
        }
    })

    $btnSearchApps.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Поиск установленных программ" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteInstalledApps -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            $apps = @($data)
            if ($apps.Count -eq 0) {
                Write-ErrorLog -LogBox $global:txtLog -Message "Программы не найдены." -TargetPC "General"
                return
            }
            Write-SuccessLog -LogBox $global:txtLog -Message ("Получено записей о программах: {0}" -f $apps.Count) -TargetPC "General"
            $formApps = New-Object System.Windows.Forms.Form
            $formApps.Text = "Установленные программы"
            $formApps.Size = New-Object System.Drawing.Size(760, 420)
            $formApps.BackColor = $bgColor
            $formApps.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(725, 360)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.SelectionMode = 'FullRowSelect'
            $grid.DataSource = [System.Collections.ArrayList]@($apps)
            $formApps.Controls.Add($grid)

            [DarkTitleBar]::Apply($formApps.Handle)
            [void]$formApps.ShowDialog()
            $formApps.Dispose()
        }
    })

    $btnProcesses.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Список процессов (Топ 20 по RAM)" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteProcesses -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            $procs = @($data)
            if ($procs.Count -eq 0) {
                Write-ErrorLog -LogBox $global:txtLog -Message "Процессы не получены." -TargetPC "General"
                return
            }
            Write-SuccessLog -LogBox $global:txtLog -Message ("Загружено процессов: {0}" -f $procs.Count) -TargetPC "General"
            $formProcs = New-Object System.Windows.Forms.Form
            $formProcs.Text = "Процессы (Топ 20 по RAM)"
            $formProcs.Size = New-Object System.Drawing.Size(720, 420)
            $formProcs.BackColor = $bgColor
            $formProcs.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(685, 310)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.SelectionMode = 'FullRowSelect'
            $grid.DataSource = [System.Collections.ArrayList]@($procs)
            $formProcs.Controls.Add($grid)

            $btnKill = New-Object System.Windows.Forms.Button
            $btnKill.Text = "Завершить процесс"
            $btnKill.Location = New-Object System.Drawing.Point(10, 335)
            $btnKill.Size = New-Object System.Drawing.Size(180, 30)
            $btnKill.BackColor = $dangerColor
            $btnKill.ForeColor = $darkText
            $btnKill.FlatStyle = 'Flat'
            $formProcs.Controls.Add($btnKill)

            $btnKill.Add_Click({
                if ($grid.SelectedRows.Count -eq 0) { return }
                $row = $grid.SelectedRows[0]
                $pId = $row.Cells["Id"].Value
                $pName = $row.Cells["ProcessName"].Value
                if ([System.Windows.Forms.MessageBox]::Show("Завершить $pName (ID $pId)?", "Подтверждение", "YesNo") -eq "Yes") {
                    $formProcs.Close()
                    Start-BackgroundAction -CommandTitle ("Завершение процесса {0} (ID {1})" -f $pName, $pId) -ArgsMap @{ Targets = $targets; PId = $pId; PName = $pName } -WorkerBlock {
                        Stop-RemoteProcess -Session $ArgsMap.Targets -ProcessId $ArgsMap.PId -ProcessName $ArgsMap.PName
                    } -OnComplete {
                        param($resData)
                        foreach ($r in @($resData)) { Write-RemoteResult -ResultObject $r }
                    }
                }
            })

            [DarkTitleBar]::Apply($formProcs.Handle)
            [void]$formProcs.ShowDialog()
            $formProcs.Dispose()
        }
    })

    $btnEventLogs.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        if ($targets.Count -eq 0) { return }
        $logInput = [Microsoft.VisualBasic.Interaction]::InputBox("Введите имя журнала (System, Application, Security):", "Журналы Windows", "System")
        if ([string]::IsNullOrWhiteSpace($logInput)) { return }
        $logNameFinal = $logInput.Trim()
        $script:CurrentLogName = $logNameFinal

        Start-BackgroundAction -CommandTitle ("Журнал Windows: {0}" -f $logNameFinal) -ArgsMap @{ Targets = $targets; LogName = $logNameFinal } -WorkerBlock {
            Get-RemoteEventLogs -Session $ArgsMap.Targets -LogName ([string]$ArgsMap.LogName) -MaxEvents 30
        } -OnComplete {
            param($data)
            $events = @($data)
            $activeLog = $script:CurrentLogName
            if ($events.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$events[0].LogName)) {
                $activeLog = [string]$events[0].LogName
            }
            if ([string]::IsNullOrWhiteSpace($activeLog)) { $activeLog = "System" }

            if ($events.Count -eq 0) {
                Write-ErrorLog -LogBox $global:txtLog -Message ("Записи в журнале '{0}' не найдены." -f $activeLog) -TargetPC "General"
                return
            }

            Write-SuccessLog -LogBox $global:txtLog -Message ("Загружено записей из '{0}': {1}" -f $activeLog, $events.Count) -TargetPC "General"
            $formLogs = New-Object System.Windows.Forms.Form
            $formLogs.Text = "Журнал Windows: $activeLog"
            $formLogs.Size = New-Object System.Drawing.Size(860, 440)
            $formLogs.BackColor = $bgColor
            $formLogs.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(825, 380)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.SelectionMode = 'FullRowSelect'
            $grid.DataSource = [System.Collections.ArrayList]@($events)
            $formLogs.Controls.Add($grid)

            [DarkTitleBar]::Apply($formLogs.Handle)
            [void]$formLogs.ShowDialog()
            $formLogs.Dispose()
        }
    })

    $btnServices.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        $filter = [Microsoft.VisualBasic.Interaction]::InputBox("Введите имя службы:", "Поиск служб", "")
        if ($null -eq $filter -or $filter -eq "") { return }
        Start-BackgroundAction -CommandTitle ("Поиск служб: {0}" -f $filter) -ArgsMap @{ Targets = $targets; Flt = $filter } -WorkerBlock {
            Get-RemoteServices -Session $ArgsMap.Targets -Filter $ArgsMap.Flt
        } -OnComplete {
            param($data)
            $services = @($data)
            if ($services.Count -eq 0) {
                Write-ErrorLog -LogBox $global:txtLog -Message "Службы не найдены." -TargetPC "General"
                return
            }
            Write-SuccessLog -LogBox $global:txtLog -Message ("Найдено служб: {0}" -f $services.Count) -TargetPC "General"
            $formSrv = New-Object System.Windows.Forms.Form
            $formSrv.Text = "Службы"
            $formSrv.Size = New-Object System.Drawing.Size(700, 400)
            $formSrv.BackColor = $bgColor
            $formSrv.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(660, 280)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.SelectionMode = 'FullRowSelect'
            $grid.DataSource = [System.Collections.ArrayList]@($services)
            $formSrv.Controls.Add($grid)

            $btnRestartSrv = New-Object System.Windows.Forms.Button
            $btnRestartSrv.Text = "Перезапустить"
            $btnRestartSrv.Location = New-Object System.Drawing.Point(10, 310)
            $btnRestartSrv.Size = New-Object System.Drawing.Size(200, 30)
            $btnRestartSrv.BackColor = $actionColor
            $btnRestartSrv.ForeColor = $darkText
            $btnRestartSrv.FlatStyle = 'Flat'
            $formSrv.Controls.Add($btnRestartSrv)

            $btnRestartSrv.Add_Click({
                if ($grid.SelectedRows.Count -eq 0) { return }
                $row = $grid.SelectedRows[0]
                $sName = $row.Cells["Name"].Value
                $formSrv.Close()
                Start-BackgroundAction -CommandTitle ("Перезапуск службы {0}" -f $sName) -ArgsMap @{ Targets = $targets; Svc = $sName } -WorkerBlock {
                    Restart-RemoteService -Session $ArgsMap.Targets -ServiceName $ArgsMap.Svc
                } -OnComplete {
                    param($resData)
                    foreach ($r in @($resData)) { Write-RemoteResult -ResultObject $r }
                }
            })

            [DarkTitleBar]::Apply($formSrv.Handle)
            [void]$formSrv.ShowDialog()
            $formSrv.Dispose()
        }
    })

    $btnUsers.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Активные сессии пользователей" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteSessions -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            $sessions = @($data)
            if ($sessions.Count -eq 0) {
                Write-StepLog -LogBox $global:txtLog -Message "Нет активных сессий." -TargetPC "General"
                return
            }
            Write-SuccessLog -LogBox $global:txtLog -Message ("Найдено сессий: {0}" -f $sessions.Count) -TargetPC "General"
            $formUsers = New-Object System.Windows.Forms.Form
            $formUsers.Text = "Сессии"
            $formUsers.Size = New-Object System.Drawing.Size(600, 350)
            $formUsers.BackColor = $bgColor
            $formUsers.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(560, 230)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.SelectionMode = 'FullRowSelect'
            $grid.DataSource = [System.Collections.ArrayList]@($sessions)
            $formUsers.Controls.Add($grid)

            $btnLogoff = New-Object System.Windows.Forms.Button
            $btnLogoff.Text = "Выйти"
            $btnLogoff.Location = New-Object System.Drawing.Point(10, 260)
            $btnLogoff.BackColor = $dangerColor
            $btnLogoff.ForeColor = $darkText
            $btnLogoff.FlatStyle = 'Flat'
            $formUsers.Controls.Add($btnLogoff)

            $btnLogoff.Add_Click({
                if ($grid.SelectedRows.Count -eq 0) { return }
                $sId = $grid.SelectedRows[0].Cells["ID"].Value
                if ([System.Windows.Forms.MessageBox]::Show("Завершить сессию ID $sId?", "Подтверждение", "YesNo") -eq "Yes") {
                    $formUsers.Close()
                    Start-BackgroundAction -CommandTitle ("Завершение сессии ID {0}" -f $sId) -ArgsMap @{ Targets = $targets; SId = $sId } -WorkerBlock {
                        Invoke-ParallelRemote -ComputerNames $ArgsMap.Targets -ExtraArgs @($ArgsMap.SId) -PerComputerBlock {
                            param($pcName, $argsArr)
                            $idVal = $argsArr[0]
                            $out = Invoke-RemoteScriptBlock $pcName -ScriptBlock {
                                param($id)
                                try {
                                    logoff $id 2>&1 | Out-Null
                                    return "OK:Сессия $id завершена."
                                } catch {
                                    return ("ERR:Ошибка завершения сессии {0}: {1}" -f $id, $_.Exception.Message)
                                }
                            } -ArgumentList @($idVal)
                            $line = (($out | Where-Object { $_ -and ($_ -notmatch '^System\.Object\[\]$') }) -join " ").Trim()
                            if ($line -match "^ERR:(.*)$") {
                                [PSCustomObject]@{ PSComputerName = $pcName; Status = "err"; Output = $matches[1] }
                            } else {
                                $msg = if ($line -match "^OK:(.*)$") { $matches[1] } else { "Сессия $idVal завершена." }
                                [PSCustomObject]@{ PSComputerName = $pcName; Status = "ok"; Output = $msg }
                            }
                        }
                    } -OnComplete {
                        param($resData)
                        foreach ($r in @($resData)) { Write-RemoteResult -ResultObject $r }
                    }
                }
            })

            [DarkTitleBar]::Apply($formUsers.Handle)
            [void]$formUsers.ShowDialog()
            $formUsers.Dispose()
        }
    })

    $btnOpenPorts.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        Start-BackgroundAction -CommandTitle "Открытые порты" -ArgsMap @{ Targets = $targets } -WorkerBlock {
            Get-RemoteOpenPorts -Session $ArgsMap.Targets
        } -OnComplete {
            param($data)
            $ports = @($data)
            if ($ports.Count -eq 0) {
                Write-ErrorLog -LogBox $global:txtLog -Message "Открытые порты не получены." -TargetPC "General"
                return
            }
            Write-SuccessLog -LogBox $global:txtLog -Message ("Найдено слушающих портов: {0}" -f $ports.Count) -TargetPC "General"
            $formPorts = New-Object System.Windows.Forms.Form
            $formPorts.Text = "Порты"
            $formPorts.Size = New-Object System.Drawing.Size(750, 450)
            $formPorts.BackColor = $bgColor
            $formPorts.ForeColor = $textColor

            $grid = New-Object System.Windows.Forms.DataGridView
            $grid.Location = New-Object System.Drawing.Point(10, 10)
            $grid.Size = New-Object System.Drawing.Size(710, 380)
            $grid.BackgroundColor = $bgColor
            $grid.DefaultCellStyle.BackColor = $bgColor
            $grid.DefaultCellStyle.ForeColor = $textColor
            $grid.AutoSizeColumnsMode = 'Fill'
            $grid.ReadOnly = $true
            $grid.DataSource = [System.Collections.ArrayList]@($ports)
            $formPorts.Controls.Add($grid)

            [DarkTitleBar]::Apply($formPorts.Handle)
            [void]$formPorts.ShowDialog()
            $formPorts.Dispose()
        }
    })

    $btnDeletePath.Add_Click({
        $targets = @(Get-CleanSessionTargets)
        $path = $txtDeletePath.Text.Trim()
        if (-not $path) { return }
        if ([System.Windows.Forms.MessageBox]::Show("УДАЛИТЬ '$path'?", "ВНИМАНИЕ", "YesNo", "Warning") -eq "Yes") {
            Start-BackgroundAction -CommandTitle ("Удаление пути: {0}" -f $path) -ArgsMap @{ Targets = $targets; Path = $path } -WorkerBlock {
                Remove-RemoteItem -Session $ArgsMap.Targets -Path $ArgsMap.Path
            } -OnComplete {
                param($data)
                foreach ($r in @($data)) { Write-RemoteResult -ResultObject $r }
            }
        }
    })

    $btnOpenInstallers.Add_Click({
        if (-not (Test-Path -LiteralPath $global:InstallerDir)) {
            New-Item -ItemType Directory -Path $global:InstallerDir -Force | Out-Null
        }
        Start-Process explorer.exe -ArgumentList "`"$global:InstallerDir`""
    })

    $btnRefreshList.Add_Click({ Refresh-InstallerList })
    $btnClear.Add_Click({ $global:txtLog.Clear() })

    $btnOpenLogs.Add_Click({
        if (-not (Test-Path -LiteralPath $global:LogDir)) {
            New-Item -ItemType Directory -Path $global:LogDir -Force | Out-Null
        }
        Start-Process explorer.exe -ArgumentList "`"$global:LogDir`""
    })

    $form.Add_Shown({
        [DarkTitleBar]::Apply($form.Handle)
        Load-PCHistory
        Load-InstallerKeys
        $txtPC.Items.Clear()
        if ($global:PCHistory.Count -gt 0) {
            $txtPC.Items.AddRange($global:PCHistory)
            $txtPC.Text = $global:PCHistory[0]
        }
        Refresh-InstallerList
        $isAdmRun = Test-IsAdminRun
        $admText = if ($isAdmRun) { "ДА (администратор)" } else { "НЕТ (не администратор)" }
        Write-UILog -LogBox $global:txtLog -Message ("Программа запущена (SMB, фоновый режим). Права администратора: {0}." -f $admText) -TargetPC "General" -Color ([System.Drawing.Color]::Silver)
        if (-not $isAdmRun) {
            Write-ErrorLog -LogBox $global:txtLog -Message "Внимание: зайдено НЕ под администратором! Перезапустите от имени администратора для полной работы SMB и PsExec." -TargetPC "General"
        }
        $txtPC.Focus()
    })

    $form.Add_FormClosing({
        $pollTimer.Stop()
        if ($script:ActiveJob) {
            try { $script:ActiveJob.PS.Stop() } catch {}
            try { $script:ActiveJob.PS.Dispose() } catch {}
            try { $script:ActiveJob.RS.Close(); $script:ActiveJob.RS.Dispose() } catch {}
            $script:ActiveJob = $null
        }
    })

    [void]$form.ShowDialog()
    Disconnect-RemotePC -Session (Get-CleanSessionTargets)
}