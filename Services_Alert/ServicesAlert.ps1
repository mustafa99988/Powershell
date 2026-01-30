# ==========================================================
# Script: ServicesAlert.ps1
# Purpose: Alert if Automatic services are not running
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# ---------------- CONFIGURATION ----------------
$ServerListFile = "C:\Scripts\Servers.txt"
$SMTPServer = "smtp.yourdomain.com"
$From       = "noreply@yourdomain.com"
$To         = "IT-TEAM@yourdomain.com"
$Subject    = "ALERT: Some Of The Services Are Not Running on VMs"
# ----------------------------------------------
$ProblemServices = @()
# Load server list
$Servers = Get-Content $ServerListFile
foreach ($Server in $Servers) {
   try {
       $Services = Invoke-Command -ComputerName $Server -ScriptBlock {
           Get-Service | Where-Object {
               $_.StartType -eq 'Automatic' -and
               $_.Status -ne 'Running'
           } | Select-Object Name, DisplayName, Status, StartType
       }
       foreach ($Svc in $Services) {
           $ProblemServices += [PSCustomObject]@{
               Server      = $Server
               ServiceName = $Svc.Name
               DisplayName = $Svc.DisplayName
               Status      = $Svc.Status
           }
       }
   }
   catch {
       $ProblemServices += [PSCustomObject]@{
           Server      = $Server
           ServiceName = "N/A"
           DisplayName = "Unable to connect to server"
           Status      = "Connection Failed"
       }
   }
}
# Exit if no issues
if ($ProblemServices.Count -eq 0) {
   Write-Host "All services are running normally."
   exit
}
# ---------------- HTML EMAIL ----------------
$TableRows = $ProblemServices | ForEach-Object {
   $color = if ($_.Status -eq "Stopped") { "#ffcccc" }
            elseif ($_.Status -eq "StartPending") { "#fff3cd" }
            else { "#f8d7da" }
   "<tr style='background-color:$color'>
<td>$($_.Server)</td>
<td>$($_.DisplayName)</td>
<td>$($_.ServiceName)</td>
<td>$($_.Status)</td>
</tr>"
}
$Body = @"
<html>
<head>
<style>
body { font-family: Arial; }
table { border-collapse: collapse; width: 100%; }
th, td { border: 1px solid #ccc; padding: 8px; text-align: left; }
th { background-color: #333; color: white; }
</style>
</head>
<body>
<h3>Automatic Services Not Running</h3>
<p>The following services are configured as <b>Automatic</b> but are not running.</p>
<table>
<tr>
<th>Server</th>
<th>Display Name</th>
<th>Service Name</th>
<th>Status</th>
</tr>
$($TableRows -join "`n")
</table>
<p><b>Action Required:</b> Please investigate and start the stopped services.</p>
<p style="color:gray;font-size:12px;">
</p>
</body>
</html>
"@
Send-MailMessage -From $From -To $To -Subject $Subject -Body $Body -BodyAsHtml -SmtpServer $SMTPServer

Write-Host "Alert has been sent through email" -ForegroundColor Green
   