<#
.SYNOPSIS
 Full Hyper-V Cluster Health Report (Nodes, CSVs, VMs, Storage, System events, Failover Cluster events)
.DESCRIPTION
 Generates a styled HTML report and emails it with the HTML attached.
 - ClusterName is pre-configured to "CLUSTER01" (change as needed)
 - CPU threshold for alerts is 70%
 - Event lookback default: 24 hours
#>
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# ==============================
# CONFIGURATION
# ==============================
$VMcred = Import-Clixml "C:\Scripts\HyperVClusterHealth\encryption.xml"
$ClusterName     = "CLUSTER01"           # <-- your cluster name
$SmtpServer      = "smtp.yourdomain.com"   # Change the SMTP Server if needed
$From            = "noreply@yourdomain.com"
$To              = "IT-TEAM@yourdomain.com"
$Subject         = "Hyper-V Cluster Health Report - $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
$ReportPath      = "C:\Scripts\HyperVClusterHealth"
$ReportFile      = "$ReportPath\HyperV_Health_Report_$(Get-Date -Format 'yyyyMMdd_HHmm').html"
$EventLookbackHr = 24                       # lookback (hours) for events
$MaxNodeEvents   = 50                       # max events per node per log
$CPUThreshold    = 70                       # CPU threshold (%) for VM alert
$MemoryThreshold = 70                       # Memory threshold (%) for VM alert
# Create folder if missing
if (!(Test-Path $ReportPath)) { New-Item -ItemType Directory -Path $ReportPath | Out-Null }
# Load Hyper-v and FailoverCluster modules (silently)
Import-Module FailoverClusters -ErrorAction SilentlyContinue
Import-Module Hyper-V -ErrorAction SilentlyContinue
# ==============================
# Color Configuration
# ==============================
function Get-BgColor {
   param([int]$value, [int]$warnThreshold, [int]$critThreshold)
   if ($value -ge $critThreshold) { return "background-color:#dc3545;color:white;" }  # red
   elseif ($value -ge $warnThreshold) { return "background-color:#ffc107;color:black;" } # orange
   else { return "background-color:#28a745;color:white;" }                            # green
}
function ConvertTo-ColorHtmlTable {
   param ($data, $section)
   if (!$data) { return "<i>No data available</i>" }
   $html = $data | ConvertTo-Html -Fragment
   # Status words coloring
   $html = $html -replace '(?i)>(Failed|Down|Critical|Error)<', '><span style="color:red;font-weight:bold;">$1</span><'
   $html = $html -replace '(?i)>(Warning|Paused|Off|Saved)<', '><span style="color:orange;font-weight:bold;">$1</span><'
   $html = $html -replace '(?i)>(Running|Online|Healthy|OK|Normal)<', '><span style="color:green;font-weight:bold;">$1</span><'
   $html = $html -replace '(?i)>(Unknown)<', '><span style="color:gray;">$1</span><'
   # Color percentage values like 12.34%
   $regex = [regex] '>(\d{1,3}(?:\.\d{1,2})?)%<'
   $html = $regex.Replace($html, {
       param($m)
       $val = [double]$m.Groups[1].Value
       if ($val -lt 15) {
           return "><span style='color:white;background-color:#dc3545;font-weight:bold;padding:2px 4px;border-radius:3px;'>$val%</span><"
       } elseif ($val -lt 30) {
           return "><span style='color:black;background-color:#ffc107;font-weight:bold;padding:2px 4px;border-radius:3px;'>$val%</span><"
       } else {
           return "><span style='color:white;background-color:#28a745;padding:2px 4px;border-radius:3px;'>$val%</span><"
       }
   })
   return $html
}
# ==============================
# VMs Data Collection
# ==============================
Write-Host "Collecting cluster nodes..."
try {
   $ClusterNodesRaw = Get-ClusterNode -Cluster $ClusterName -ErrorAction Stop
} catch {
   Write-Host "Failed to query cluster nodes for $ClusterName $($_.Exception.Message)" -ForegroundColor Red
   exit 1
}
$ClusterNodes = $ClusterNodesRaw | Select-Object Name, State
Write-Host "Collecting VM info (enhanced)..."
$VMs = @()
$VMDrives = @()
try {
   $vmGroups = Get-ClusterGroup -Cluster $ClusterName -ErrorAction Stop | Where-Object GroupType -eq 'VirtualMachine'
   foreach ($g in $vmGroups) {
       $vmName = $g.Name
       $owner  = $g.OwnerNode.Name
       $vmObj  = Get-VM -Name $vmName -ComputerName $owner -ErrorAction SilentlyContinue
       if ($vmObj) {
           $cpu = if ($vmObj.CPUUsage) { [int]$vmObj.CPUUsage } else { 0 }
           $cpuStatus = if ($cpu -ge $CPUThreshold) { "High" } else { "Normal" }
           $HighMemCount = ($VMs | Where-Object { $_.GuestMemPercent -ne $null -and $_.GuestMemPercent -ge $MemoryThreshold }).Count
           # Heartbeat mapping
           $heartbeatStatus = switch ($vmObj.Heartbeat) {
               "OkApplicationsUnknown" { "Healthy" }
               "Ok"                    { "Healthy" }
               "Unknown"               { "Unknown" }
               "Warning"               { "Warning" }
               "NoContact"             { "Critical" }
               default                 { "Unknown" }
           }
           # State health mapping
           $stateStatus = switch ($vmObj.State) {
               "Running"   { "Healthy" }
               "Off"       { "Warning" }
               "Saved"     { "Warning" }
               "Paused"    { "Critical" }
               "Failed"    { "Critical" }
               "Critical"  { "Critical" }
               default     { "Unknown" }
           }
$guestCPU = $null
$guestMemTotalGB = $null
$guestMemUsedGB = $null
$guestMemPercent = $null
$guestDrives = @()
try {
   if ($VMcred -and $owner -ne $env:COMPUTERNAME) {
       # Remote to owner host, then use PS Direct into VM
       $guestResult = Invoke-Command -ComputerName $owner -Credential $VMcred -ScriptBlock {
           param($vmNameInner)
           Invoke-Command -VMName $vmNameInner -Credential $using:VMcred -ScriptBlock {
               $cpuSample = (Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples.CookedValue
               $os = Get-CimInstance Win32_OperatingSystem
               $memTotalMB = [double]$os.TotalVisibleMemorySize/1024
               $memFreeMB  = [double]$os.FreePhysicalMemory/1024
               $memUsedMB  = $memTotalMB - $memFreeMB
               $memPercent = if ($memTotalMB -gt 0) { [math]::Round(($memUsedMB / $memTotalMB) * 100, 2) } else { 0 }
               $drives = Get-CimInstance Win32_LogicalDisk |
                   Where-Object { $_.DriveType -eq 3 } |
                   Select-Object DeviceID,
                       @{Name='SizeGB';Expression={[math]::Round($_.Size/1GB,2)}},
                       @{Name='FreeGB';Expression={[math]::Round($_.FreeSpace/1GB,2)}},
                       @{Name='UsedPercent';Expression={ if ($_.Size -gt 0) {[math]::Round((($_.Size - $_.FreeSpace)/$_.Size) * 100, 2)} else {0} }}
               [PSCustomObject]@{
                   CPU        = [math]::Round($cpuSample, 2)
                   MemTotalGB = [math]::Round(($memTotalMB/1024), 2)
                   MemUsedGB  = [math]::Round(($memUsedMB/1024), 2)
                   MemPercent = $memPercent
                   Drives     = $drives
               }
           } -ErrorAction Stop
       } -ArgumentList $vmName -ErrorAction Stop
   } elseif ($owner -eq $env:COMPUTERNAME) {
       # VM is running on this host, use PS Direct locally
       $guestResult = Invoke-Command -VMName $vmName -Credential $VMcred -ScriptBlock {
           $cpuSample = (Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples.CookedValue
           $os = Get-CimInstance Win32_OperatingSystem
           $memTotalMB = [double]$os.TotalVisibleMemorySize/1024
           $memFreeMB  = [double]$os.FreePhysicalMemory/1024
           $memUsedMB  = $memTotalMB - $memFreeMB
           $memPercent = if ($memTotalMB -gt 0) { [math]::Round(($memUsedMB / $memTotalMB) * 100, 2) } else { 0 }
           $drives = Get-CimInstance Win32_LogicalDisk |
               Where-Object { $_.DriveType -eq 3 } |
               Select-Object DeviceID,
                   @{Name='SizeGB';Expression={[math]::Round($_.Size/1GB,2)}},
                   @{Name='FreeGB';Expression={[math]::Round($_.FreeSpace/1GB,2)}},
                   @{Name='UsedPercent';Expression={ if ($_.Size -gt 0) {[math]::Round((($_.Size - $_.FreeSpace)/$_.Size) * 100, 2)} else {0} }}
           [PSCustomObject]@{
               CPU        = [math]::Round($cpuSample, 2)
               MemTotalGB = [math]::Round(($memTotalMB/1024), 2)
               MemUsedGB  = [math]::Round(($memUsedMB/1024), 2)
               MemPercent = $memPercent
               Drives     = $drives
           }
       } -ErrorAction Stop
   }
   if ($guestResult) {
       $guestCPU        = $guestResult.CPU
       $guestMemTotalGB = $guestResult.MemTotalGB
       $guestMemUsedGB  = $guestResult.MemUsedGB
       $guestMemPercent = $guestResult.MemPercent
       $guestDrives     = $guestResult.Drives
   }
} catch {
   # If anything fails, guest metrics remain null
}

           # Host-level memory metrics (Hyper-V)
$assignedGB = [math]::Round(($vmObj.MemoryAssigned / 1GB), 2)
$demandGB   = [math]::Round(($vmObj.MemoryDemand  / 1GB), 2)
 
# Calculate Memory % = Demand / Assigned
$memPercent = if ($assignedGB -gt 0) {
    [math]::Round((($demandGB / $assignedGB) * 100), 2)
} else {
    0
}
 
# Store into VM object
$VMs += [PSCustomObject]@{
    VMName            = $vmName
    State             = $vmObj.State
    Heartbeat         = ($vmObj.Heartbeat -replace "ApplicationsUnknown","")
    CPUUsage          = if ($guestCPU -ne $null) { ("{0}%" -f [math]::Round($guestCPU,0)) } else { "$cpu%" }
    MemoryAssignedGB  = $assignedGB
    MemoryDemandGB    = $demandGB
    MemPercent        = $memPercent
    GuestMemUsedGB    = $guestMemUsedGB
    GuestMemTotalGB   = $guestMemTotalGB
    GuestMemPercent   = $guestMemPercent
    Uptime            = "{0}d {1}h" -f $vmObj.Uptime.Days, $vmObj.Uptime.Hours
    HostNode          = $owner
}
           if ($guestDrives) {
               foreach ($d in $guestDrives) {
                   $VMDrives += [PSCustomObject]@{
                       VMName      = $vmName
                       Drive       = $d.DeviceID
                       SizeGB      = $d.SizeGB
                       FreeGB      = $d.FreeGB
                       UsedPercent = $d.UsedPercent
                       HealthStatus = if ($d.UsedPercent -ge 90) { 'Critical' } elseif ($d.UsedPercent -ge 75) { 'Warning' } else { 'Healthy' }
                   }
               }
           }

} else {
$assignedGB = [math]::Round(($vmObj.MemoryAssigned / 1GB), 2)
$demandGB   = [math]::Round(($vmObj.MemoryDemand  / 1GB), 2)
 
# Calculate Memory % = Demand / Assigned
$memPercent = if ($assignedGB -gt 0) {
    [math]::Round((($demandGB / $assignedGB) * 100), 2)
} else {
    0
}
 
# Store into VM object
$VMs += [PSCustomObject]@{
    VMName            = $vmName
    State             = $vmObj.State
    Heartbeat         = ($vmObj.Heartbeat -replace "ApplicationsUnknown","")
    CPUUsage          = "$cpu%"
    MemoryAssignedGB  = $assignedGB
    MemoryDemandGB    = $demandGB
    MemPercent        = $memPercent
    Uptime            = "{0}d {1}h" -f $vmObj.Uptime.Days, $vmObj.Uptime.Hours
    HostNode          = $owner
}

}
   }
   # sort by CPU desc (highest first)
   $VMs = $VMs | Sort-Object -Property RawCPU -Descending
} catch {
   Write-Host "Failed to collect VM info: $($_.Exception.Message)" -ForegroundColor Yellow
}
Write-Host "Collecting storage volumes..."
$StorageInfo = @()
try {
   $vols = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -ne $null }
   foreach ($v in $vols) {
       $freePct = if ($v.Size) { [math]::Round(($v.SizeRemaining / $v.Size * 100),2) } else { 0 }
       $StorageInfo += [PSCustomObject]@{
           DriveLetter = $v.DriveLetter
           FileSystemLabel = $v.FileSystemLabel
           'Size (GB)' = [math]::Round($v.Size/1GB,2)
           'Free (GB)' = [math]::Round($v.SizeRemaining/1GB,2)
           'Free (%)'  = "$freePct%"
           HealthStatus = if ($v.HealthStatus) { $v.HealthStatus } else { "Unknown" }
       }
   }
} catch {
   Write-Host "Failed to collect storage volumes: $($_.Exception.Message)" -ForegroundColor Yellow
}
# ==============================
# EVENT LOG COLLECTION: SYSTEM (per node)
# ==============================
Write-Host "Collecting System events (last $EventLookbackHr hours)..."
$SystemEventSummary = @()
foreach ($node in $ClusterNodes.Name) {
   try {
       $events = Get-WinEvent -ComputerName $node -FilterHashtable @{
           LogName   = 'System'
           Level     = 1,2,3
           StartTime = (Get-Date).AddHours(-$EventLookbackHr)
       } -ErrorAction SilentlyContinue | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, Message -First $MaxNodeEvents
       if ($events -and $events.Count -gt 0) {
           $SystemEventSummary += [PSCustomObject]@{
               Node   = $node
               Events = ($events | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, @{n='Message';e={($_.Message -replace "`r`n"," " )}} | ConvertTo-Html -Fragment)
           }
       } else {
           $SystemEventSummary += [PSCustomObject]@{
               Node   = $node
               Events = "<i>No critical/error/warning system events in the last $EventLookbackHr hours.</i>"
           }
       }
   } catch {
       $SystemEventSummary += [PSCustomObject]@{
           Node   = $node
           Events = "<span style='color:red;'>Failed to retrieve System logs from $node $($_.Exception.Message)</span>"
       }
   }
}
# ==============================
# EVENT LOG COLLECTION: FAILOVER CLUSTER MANAGER (per node)
# ==============================
Write-Host "Collecting Failover Cluster Manager events (last $EventLookbackHr hours)..."
$ClusterEventSummary = @()
foreach ($node in $ClusterNodes.Name) {
   try {
       $clusterEvents = Get-WinEvent -ComputerName $node -FilterHashtable @{
           LogName   = 'Microsoft-Windows-FailoverClustering/Operational'
           Level     = 1,2,3
           StartTime = (Get-Date).AddHours(-$EventLookbackHr)
       } -ErrorAction SilentlyContinue | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, Message -First $MaxNodeEvents
       if ($clusterEvents -and $clusterEvents.Count -gt 0) {
           $ClusterEventSummary += [PSCustomObject]@{
               Node   = $node
               Events = ($clusterEvents | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, @{n='Message';e={($_.Message -replace "`r`n"," " )}} | ConvertTo-Html -Fragment)
           }
       } else {
           $ClusterEventSummary += [PSCustomObject]@{
               Node   = $node
               Events = "<i>No Failover Cluster Manager warnings or errors in the last $EventLookbackHr hours.</i>"
           }
       }
   } catch {
       $ClusterEventSummary += [PSCustomObject]@{
           Node   = $node
           Events = "<span style='color:red;'>Failed to retrieve Failover Clustering logs from $node $($_.Exception.Message)</span>"
       }
   }
}
# ==============================
# SUMMARY STATISTICS
# ==============================
$NodeTotal   = $ClusterNodes.Count
$NodeOnline  = ($ClusterNodes | Where-Object {$_.State -eq 'Up'}).Count
$NodeDown    = $NodeTotal - $NodeOnline
$VMTotal     = $VMs.Count
$VMRunning   = ($VMs | Where-Object { $_.State -eq 'Running' }).Count
$VMOff       = ($VMs | Where-Object { $_.State -eq 'Off' }).Count
$HighCPUVMs  = ($VMs | Where-Object { $_.CPUHealthStatus -eq 'High' }).Count
$HBWarnings  = ($VMs | Where-Object { $_.HeartbeatHealth -eq 'Warning' }).Count
$HBCritical  = ($VMs | Where-Object { $_.HeartbeatHealth -eq 'Critical' }).Count
$CriticalVMs = ($VMs | Where-Object { $_.StateHealth -eq 'Critical' }).Count
$CSVTotal    = $CSVStatus.Count
$CSVHealthy  = ($CSVStatus | Where-Object {$_.State -eq 'Online'}).Count
$CSVProblem  = $CSVTotal - $CSVHealthy
$StorageLow  = ($VMDrives | Where-Object { (100 - $_.UsedPercent) -lt 15 }).Count
$StorageWarn = ($VMDrives | Where-Object {
   $freePct = 100 - $_.UsedPercent
   ($freePct -lt 30 -and $freePct -ge 15)
}).Count
# Lowest storage VM (least free percentage across all drives)
if ($VMDrives.Count -gt 0) {
   $LowestStorageVM = $VMDrives |
       Sort-Object { 100 - $_.UsedPercent } | Select-Object -First 1
   $LowestVMName   = $LowestStorageVM.VMName
   $LowestVMDrive  = $LowestStorageVM.Drive
   $LowestVMFree   = [math]::Round(100 - $LowestStorageVM.UsedPercent, 2)
} else {
   $LowestVMName  = "N/A"
   $LowestVMDrive = "-"
   $LowestVMFree  = "N/A"
}
# Average free space across all VM drives
if ($VMDrives.Count -gt 0) {
   $AvgFreeSpace = [math]::Round( ( ($VMDrives | ForEach-Object { 100 - $_.UsedPercent }) | Measure-Object -Average ).Average , 2)
} else {
   $AvgFreeSpace = "N/A"
}
# Sorted list of VMs by lowest free percentage
$VMStorageSorted = $VMDrives |
   Sort-Object { 100 - $_.UsedPercent }, VMName
# Bar color based on avg free space
$AvgFreeColor = if ($AvgFreeSpace -lt 15) { 'red' }
               elseif ($AvgFreeSpace -lt 30) { 'orange' }
               else { 'green' }
# Generate bar
$AvgFreeBar = "<div style='width:150px; height:10px; background-color:lightgray;'>
<div style='width:$AvgFreeSpace%; height:10px; background-color:$AvgFreeColor;'></div>
</div>"

# ==============================
# HTML REPORT GENERATION
# ==============================
Write-Host "Building HTML report..."
$style = @"
<style>
body { font-family: Arial,Helvetica,sans-serif; background: #f9f9f9; color: #333; margin: 10px; }
h1 { background-color: #004085; color: white; padding: 12px; margin-bottom: 8px; }
h2 { background-color: #0078d7; color: white; padding: 8px; margin-top: 16px; }
h3 { color: #004085; margin-bottom: 2px; }
table { border-collapse: collapse; width: 100%; margin-bottom: 18px; }
th, td { border: 1px solid #ccc; padding: 6px; text-align: left; vertical-align: top; }
th { background-color: #0078d7; color: white; }
tr:nth-child(even) { background-color: #f2f2f2; }
.summary-table td, .summary-table th { text-align: center; font-weight: bold; padding: 12px; }
.small { font-size: 11px; color: #666; }
</style>
"@
# Dynamic background colors for the overall summary
$NodeBg  = Get-BgColor -value $NodeDown -warnThreshold 1 -critThreshold 1
$VMBg    = Get-BgColor -value $CriticalVMs -warnThreshold 1 -critThreshold 1
$CSVbg   = Get-BgColor -value $CSVProblem -warnThreshold 1 -critThreshold 1
$DiskBg  = Get-BgColor -value $StorageLow -warnThreshold 1 -critThreshold 1
# Top summary with dashboards + VM mini-summary
$SummaryHTML = @"
<h2>Summary Dashboard</h2>
<table class='summary-table'>
<tr><th>Cluster Nodes</th><th>VMs</th><th>CSVs</th><th>Storage</th></tr>
<tr>
<td style='$NodeBg'>🖥️ Total: $NodeTotal<br/>✅ Online: $NodeOnline<br/>❌ Down: $NodeDown</td>
<td style='$VMBg'>💻 Total: $VMTotal<br/>🟢 Running: $VMRunning<br/>⚪ Off: $VMOff<br/>🔴 Critical VMs: $CriticalVMs</td>
<td style='$CSVbg'>📁 Total: $CSVTotal<br/>🟢 Healthy: $CSVHealthy<br/>🟠 Issues: $CSVProblem</td>
<td style='$DiskBg'>💾 Low (<15% Free): $StorageLow<br/>⚠️ Warning (<30% Free): $StorageWarn</td>
</tr>
</table>
<h2>VM Summary</h2>
<table>
<tr><th>Metric</th><th>Value</th></tr>
<tr><td>Total VMs</td><td>$VMTotal</td></tr>
<tr><td>Running VMs</td><td>$VMRunning</td></tr>
<tr><td>Powered Off VMs</td><td>$VMOff</td></tr>
<tr><td>High CPU VMs (≥ $CPUThreshold`%)</td><td style='color:red;'>$HighCPUVMs</td></tr>
<tr><td>High Memory VMs (≥ $MemoryThreshold`%)</td><td style='color:red;'>$HighMemCount</td></tr>
<tr><td>Heartbeat Warnings</td><td style='color:orange;'>$HBWarnings</td></tr>
<tr><td>Heartbeat Critical</td><td style='color:red;'>$HBCritical</td></tr>
<tr><td>Critical State VMs</td><td style='color:red;'>$CriticalVMs</td></tr>
</table>
"@
# Build the rest of the HTML report
$HTMLReport = @"
<html>
<head>$style</head>
<body>
<h1>Hyper-V Cluster Health Report</h1>
<p class='small'><b>Generated:</b> $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') &nbsp; | &nbsp; <b>Cluster:</b> $ClusterName</p>
$SummaryHTML
<h2>Cluster Nodes</h2>
$(ConvertTo-ColorHtmlTable -data $ClusterNodes -section "Nodes")
<h2>Virtual Machines</h2>
<table>
<tr>
<th>VM Name</th>
<th>State</th>
<th>Heartbeat</th>
<th>CPU Usage (%)</th>
<th>Assigned Memory (GB)</th><th>Memory Usage (%)</th>
<th>Uptime</th>
<th>Host Node</th>
</tr>
"@
# VM rows with color-coding

# Sort VMs: highest Memory % first, then CPU, then name
$VMs = $VMs | Sort-Object -Property @{Expression='GuestMemPercent';Descending=$true},
    @{Expression={ [int](($_.CPUUsage -replace '%', '')) };Descending=$true},
    'VMName'

function Get-MemColor {
    param([double]$Percent)
    if ($Percent -ge 90) { return "red" }
    elseif ($Percent -ge 75) { return "orange" }
    else { return "green" }
}

function Get-MemBar {
    param([double]$Percent)
    $width = [math]::Min([math]::Max([math]::Round($Percent),0),100)
    return "<div style='width:100px;height:10px;border:1px solid #999;'>
<div style='height:100%;width:${width}%;background-color:#0078d7;'></div>
</div>"
}

foreach ($vm in $VMs) {
   $cpuColor = if ($vm.CPUHealthStatus -eq "High") { "red" } else { "black" }
   $stateColor = switch ($vm.StateHealth) {
       "Healthy"   { "green" }
       "Warning"   { "orange" }
       "Critical"  { "red" }
       default     { "black" }
   }
   $hbColor = switch ($vm.HeartbeatHealth) {
       "Healthy"  { "green" }
       "Warning"  { "orange" }
       "Critical" { "red" }
       default    { "black" }
   }
   $memColor = Get-MemColor -Percent $vm.GuestMemPercent
$memBar   = Get-MemBar -Percent $vm.GuestMemPercent

$HTMLReport += "<tr>
<td>$($vm.VMName)</td>
<td><span style='color:$stateColor;'>$($vm.State)</span></td>
<td><span style='color:$hbColor;'>$($vm.Heartbeat)</span></td>
<td><span style='color:$cpuColor;'>$($vm.CPUUsage)</span></td>
<td>$($vm.MemoryAssignedGB)</td>
<td><span style='color:$memColor;font-weight:bold;'>$($vm.GuestMemPercent)%</span><br/>$memBar</td>
<td>$($vm.Uptime)</td>
<td>$($vm.HostNode)</td>
</tr>`n"
}
$HTMLReport += "</table>`n"

if ($VMDrives.Count -gt 0) {
    $HTMLReport += "<h2>VM Drives</h2>`n"
    $HTMLReport += "<table>`n<tr><th>VM Name</th><th>Drive</th><th>Size (GB)</th><th>Free (GB)</th><th>Used (%)</th><th>HealthStatus</th></tr>`n"
    foreach ($drv in $VMDrives) {
        $driveColor = if ($drv.UsedPercent -ge 90) { 'red' } elseif ($drv.UsedPercent -ge 75) { 'orange' } else { 'green' }
        $HTMLReport += "<tr><td>$($drv.VMName)</td><td>$($drv.Drive)</td><td>$($drv.SizeGB)</td><td>$($drv.FreeGB)</td><td><span style='color:$driveColor;font-weight:bold;'>$($drv.UsedPercent)%</span></td><td>$($drv.HealthStatus)</td></tr>`n"
    }
    $HTMLReport += "</table>`n"
}
# Storage and events
$HTMLReport += "<h2>Storage Volumes</h2>"
$HTMLReport += "$(ConvertTo-ColorHtmlTable -data $StorageInfo -section 'Storage')`n"
$HTMLReport += "<h2>Failover Cluster Manager Events (per node) - Last $EventLookbackHr hours</h2>`n"
foreach ($entry in $ClusterEventSummary) {
   $HTMLReport += "<h3>$($entry.Node)</h3>`n"
   $HTMLReport += $entry.Events
   $HTMLReport += "`n"
}
$HTMLReport += "<h2>System Events (per node) - Last $EventLookbackHr hours</h2>`n"
foreach ($entry in $SystemEventSummary) {
   $HTMLReport += "<h3>$($entry.Node)</h3>`n"
   $HTMLReport += $entry.Events
   $HTMLReport += "`n"
}

$HTMLReport += "</body></html>"
# Save HTML file
$HTMLReport | Out-File -FilePath $ReportFile -Encoding UTF8
# ==============================
# EMAIL SENDING
# ==============================
Write-Host "Sending report to $To via $SmtpServer..."
try {
   $bodyHtml = Get-Content $ReportFile -Raw
   Send-MailMessage -From $From -To $To -Subject $Subject -BodyAsHtml $bodyHtml -Attachments $ReportFile -SmtpServer $SmtpServer -ErrorAction Stop
   Write-Host "Report sent successfully." -ForegroundColor Green
} catch {
   Write-Host "Failed to send email: $($_.Exception.Message)" -ForegroundColor Red
   Write-Host "Saved report to: $ReportFile" -ForegroundColor Cyan
}
# Deleting The File After Sending.
Remove-Item -Path $ReportFile -Force -ErrorAction SilentlyContinue
# End