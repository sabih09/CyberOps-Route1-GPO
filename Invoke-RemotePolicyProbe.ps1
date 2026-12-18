# Invoke-RemotePolicyProbe.ps1 - CyberOps Route 2 Compliance Audit
$Targets = @("10.120.148.208", "MEMBER1_IP", "MEMBER2_IP", "MEMBER4_IP")
$Ports   = @(80, 3389, 22, 8291)
$AuditResults = @()

$MyIPs = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike "127.*" }).IPAddress

foreach ($IP in $Targets) {
    Write-Host "`n[*] Probing target: $IP..." -ForegroundColor Cyan
    $IsOnline = Test-Connection -ComputerName $IP -Count 1 -Quiet

    # 1. Port Scan Matrix (80, 3389, 22, 8291)
    $PortStatus = [ordered]@{}
    foreach ($Port in $Ports) {
        $Tcp = Test-NetConnection -ComputerName $IP -Port $Port -WarningAction SilentlyContinue
        $PortStatus["Port_$Port"] = if ($Tcp.TcpTestSucceeded) { "OPEN" } else { "CLOSED" }
    }

    # 2. Default fields
    $OSBuild        = "Unreachable"
    $RDPState       = $PortStatus["Port_3389"]
    $FirewallStatus = "Unknown"
    $DefragOutput   = "Skipped (Host offline or WinRM blocked)"

    if ($IsOnline) {
        try {
            if ($MyIPs -contains $IP) {
                $os = Get-CimInstance Win32_OperatingSystem
                $OSBuild = "$($os.Caption) (Build $($os.BuildNumber))"
                $FirewallStatus = (Get-NetFirewallProfile | ForEach-Object { "$($_.Name):$($_.Enabled)" }) -join "; "
                $DefragOutput = (defrag C: /U /V 2>&1 | Out-String).Trim()
            } else {
                $RemoteData = Invoke-Command -ComputerName $IP -ScriptBlock {
                    $os = Get-CimInstance Win32_OperatingSystem
                    $fw = (Get-NetFirewallProfile | ForEach-Object { "$($_.Name):$($_.Enabled)" }) -join "; "
                    $defrag = defrag C: /U /V 2>&1 | Out-String
                    [PSCustomObject]@{
                        OSBuild  = "$($os.Caption) (Build $($os.BuildNumber))"
                        Firewall = $fw
                        Defrag   = $defrag.Trim()
                    }
                } -ErrorAction Stop
                $OSBuild        = $RemoteData.OSBuild
                $FirewallStatus = $RemoteData.Firewall
                $DefragOutput   = $RemoteData.Defrag
            }
        } catch {
            $DefragOutput = "WinRM Error: $($_.Exception.Message)"
        }
    }

    $AuditResults += [PSCustomObject]@{
        TargetIP       = $IP
        Online         = $IsOnline
        OSBuild        = $OSBuild
        RDP_3389_State = $RDPState
        Ports          = $PortStatus
        FirewallRules  = $FirewallStatus
        DefragSummary  = $DefragOutput
        Timestamp      = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    }
}

# 3. Export Consolidated Compliance Audit Logs (JSON + TXT)
$OutputDir = "C:\Temp"
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$JsonPath = "$OutputDir\Compliance_Audit_Report.json"
$TxtPath  = "$OutputDir\Compliance_Audit_Report.txt"

$AuditResults | ConvertTo-Json -Depth 4 | Out-File -FilePath $JsonPath -Encoding UTF8
$AuditResults | Format-List | Out-File -FilePath $TxtPath -Encoding UTF8

Write-Host "`n[+] Compliance Audit Complete!" -ForegroundColor Green
Write-Host "    JSON Report: $JsonPath"
Write-Host "    TXT Report : $TxtPath"
