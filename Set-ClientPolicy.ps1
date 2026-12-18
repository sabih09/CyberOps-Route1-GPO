# Set-ClientPolicy.ps1 - CyberOps Route 1 Policy Enforcer (v2.0)
$ErrorActionPreference = "SilentlyContinue"
$WallpaperUrl  = "https://raw.githubusercontent.com/sabih09/CyberOps-Route1-GPO/main/wallpaper2.jpg"
$WallpaperPath = "C:\Windows\Temp\corporate_wallpaper.jpg"

Write-Host "[*] Executing CyberOps Route 1 Policy (v2.0)..." -ForegroundColor Cyan

# (a) Download and apply corporate desktop wallpaper
Invoke-WebRequest -Uri $WallpaperUrl -OutFile $WallpaperPath -UseBasicParsing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@
[Wallpaper]::SystemParametersInfo(20, 0, $WallpaperPath, 3) | Out-Null
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name Wallpaper -Value $WallpaperPath
Write-Host "[+] Desktop wallpaper applied: $WallpaperPath" -ForegroundColor Green

# (b) Provision local user account 'LabAdmin' and add to Administrators
$Username = "LabAdmin"
$Password = ConvertTo-SecureString "CyberOps@2026!" -AsPlainText -Force
if (-not (Get-LocalUser -Name $Username -ErrorAction SilentlyContinue)) {
    New-LocalUser -Name $Username -Password $Password -FullName "Lab Administrator" -Description "CyberOps GPO Managed Account"
    Add-LocalGroupMember -Group "Administrators" -Member $Username
    Write-Host "[+] Local user '$Username' created and added to Administrators." -ForegroundColor Green
} else {
    Write-Host "[=] Local user '$Username' already exists." -ForegroundColor Yellow
}

# (c) Enforce local account security policies
C:\Windows\System32\net.exe accounts /minpwlen:10 /maxpwage:90 /lockoutthreshold:5 | Out-Null
Write-Host "[+] Local account policies enforced (minpwlen:10, maxpwage:90, lockout:5)." -ForegroundColor Green
