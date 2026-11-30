# Start.ps1
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"" -Verb RunAs
    Exit
}

Set-Location -LiteralPath $PSScriptRoot

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ("DarkTitleBar" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class DarkTitleBar {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    public static void Apply(IntPtr handle) {
        int useDarkMode = 1;
        DwmSetWindowAttribute(handle, 20, ref useDarkMode, sizeof(int));
        DwmSetWindowAttribute(handle, 19, ref useDarkMode, sizeof(int));
    }
}
"@ -ErrorAction SilentlyContinue
}

foreach ($module in @("Utils.ps1", "Core.ps1", "Actions.ps1", "UI.ps1")) {
    $modulePath = Join-Path $PSScriptRoot $module
    if (-not (Test-Path -LiteralPath $modulePath)) {
        [System.Windows.Forms.MessageBox]::Show("Не найден файл: $modulePath", "Ошибка запуска", "OK", "Error") | Out-Null
        Exit
    }

    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($modulePath, [ref]$null, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $errText = ($parseErrors | ForEach-Object { "Строка $($_.Extent.StartLineNumber): $($_.Message)" }) -join "`n"
        [System.Windows.Forms.MessageBox]::Show("Ошибка синтаксиса в $module`:`n$errText", "Ошибка загрузки", "OK", "Error") | Out-Null
        Exit
    }

    . $modulePath
}

if (-not (Get-Command -Name "Show-MainForm" -ErrorAction SilentlyContinue)) {
    [System.Windows.Forms.MessageBox]::Show("Функция Show-MainForm не найдена в UI.ps1.", "Ошибка запуска", "OK", "Error") | Out-Null
    Exit
}

Show-MainForm