# Invoke-RemotePolicyProbe.ps1
# Remote Policy Probe for all 4 group laptops over WinRM (Port 5985)

$Targets = @(
    "10.120.148.208",  # Controller (Your Laptop)
    "10.120.148.132",  # Laptop A
    "10.120.148.237",  # Laptop C
    "10.120.136.174"   # Laptop B
)

Write-Host "Enter credentials for LabAdmin (the account created in Question 3):" -ForegroundColor Cyan
$Cred = Get-Credential -UserName "LabAdmin" -Message "Enter LabAdmin password for remote laptops"

# Ensure TrustedHosts allows connecting to all IP targets
Set-Item WSMan:\localhost\Client\TrustedHosts -Value "*" -Force | Out-Null

$ProbeScriptBlock = {
    $hostname = $env:COMPUTERNAME

    # 1. Check LabAdmin user and Administrators group membership
    $labAdmin = Get-LocalUser -Name "LabAdmin" -ErrorAction SilentlyContinue
    $labAdminExists = [bool]$labAdmin
    $isAdmin = $false
    if ($labAdminExists) {
        $admins = Get-LocalGroupMember -Group "Administrators" -ErrorAction SilentlyContinue
        $isAdmin = [bool]($admins | Where-Object { $_.Name -like "*\LabAdmin" })
    }

    # 2. Check password & lockout policy (net accounts)
    $netAccounts = (net accounts) -join "`n"
    $minPwLen   = if ($netAccounts -match "Minimum password length:\s+(\d+)") { [int]$matches[1] } else { $null }
    $maxPwAge   = if ($netAccounts -match "Maximum password age \(days\):\s+(\S+)") { $matches[1] } else { $null }
    $lockThresh = if ($netAccounts -match "Lockout threshold:\s+(\S+)") { $matches[1] } else { $null }

    # 3. Check current desktop wallpaper setting
    $wallpaper = (Get-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "WallPaper" -ErrorAction SilentlyContinue).WallPaper

    [PSCustomObject]@{
        Hostname        = $hostname
        LabAdminExists  = $labAdminExists
        LabAdminIsAdmin = $isAdmin
        MinPasswordLen  = $minPwLen
        MaxPasswordAge  = $maxPwAge
        LockoutThresh   = $lockThresh
        Wallpaper       = $wallpaper
        Timestamp       = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        Status          = "OK"
    }
}

$Results = @()
$LocalIP = "10.120.148.208"

foreach ($IP in $Targets) {
    Write-Host "`nProbing $IP ..." -ForegroundColor Yellow
    try {
        if ($IP -eq $LocalIP) {
            # Run locally on controller laptop to avoid self-WinRM issues
            $res = & $ProbeScriptBlock
        } else {
            $res = Invoke-Command -ComputerName $IP -Credential $Cred -ScriptBlock $ProbeScriptBlock -ErrorAction Stop
        }
        $res | Add-Member -NotePropertyName "TargetIP" -NotePropertyValue $IP -Force
        $Results += $res
        Write-Host "  [SUCCESS] $($res.Hostname) | MinPwLen: $($res.MinPasswordLen) | Lockout: $($res.LockoutThresh) | LabAdmin: $($res.LabAdminExists)" -ForegroundColor Green
    }
    catch {
        Write-Host "  [FAILED] $IP - $($_.Exception.Message)" -ForegroundColor Red
        $Results += [PSCustomObject]@{
            TargetIP  = $IP
            Hostname  = "UNREACHABLE"
            Status    = "ERROR: $($_.Exception.Message)"
            Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        }
    }
}

# Display clean summary table
Write-Host "`n=== REMOTE POLICY PROBE SUMMARY ===" -ForegroundColor Cyan
$Results | Format-Table TargetIP, Hostname, LabAdminExists, LabAdminIsAdmin, MinPasswordLen, MaxPasswordAge, LockoutThresh, Status -AutoSize

# Export to JSON
$OutFile = "$PWD\RemotePolicyProbe_Results.json"
$Results | ConvertTo-Json -Depth 4 | Set-Content -Path $OutFile -Encoding UTF8
Write-Host "Saved JSON results to: $OutFile" -ForegroundColor Green
