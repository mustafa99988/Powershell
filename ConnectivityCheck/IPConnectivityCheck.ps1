#Script to cgeck IP connectivity of assets/devices and send alert if any are unreachable
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# Path to text file containing IP addresses of the assets
$IPListFile = "C:\Scripts\IPs.txt"
# Email Configuration
$From = "noreply@yourdomain.com"
$To = "IT-TEAM@yourdomain.com"
$Subject = "Unreachable Assets(s)/Devices(s) Detected"
$SMTPServer = "smtp.yourdomain.com"  #your smtp server
# Read IP list
$IPList = Import-Csv -Path $IPListFile
# Creating Empty Array to store the unreachable IPs
$DownList = @()
# Check if the IPs are reachable
foreach ($entry in $IPList) {
   $IP = $entry.IP
   $Desc = $entry.Description
   $Cat = $entry.Category
   $reachable = Test-Connection -ComputerName $IP -Count 7 -Quiet -ErrorAction SilentlyContinue # Change the number of pings if needed from 7 to any other number
   if (-not $reachable) {
       $DownList += [PSCustomObject]@{
           IP          = $IP
           Description = $Desc
           Category    = $Cat
       }
   }
}
# Exit if all the IPs are reachable
if ($DownList.Count -eq 0) {
   Write-Host "All IPs reachable. No alert sent."
   exit
}
#Creating HTML tables grouped by category
$CategoryGroups = $DownList | Group-Object -Property Category
$TablesHtml = ""
foreach ($Group in $CategoryGroups) {
   $TablesHtml += "<h3 style='color:#003366; margin-bottom:6px; margin-top:10px; text-align:left;'>$($Group.Name)</h3>"
   $TablesHtml += "
<table border='0' cellspacing='0' cellpadding='0'
          style='border-collapse:collapse; width:30%; margin-bottom:5px;'>
<tr style='background-color:#f2f2f2; font-weight:bold; text-align:center;'>
<th style='border:1px solid #888; padding:4px 8px; text-align:center;'>IP Address</th>
<th style='border:1px solid #888; padding:4px 8px; text-align:center;'>Description</th>
</tr>"
   foreach ($item in $Group.Group) {
       $TablesHtml += "
<tr style='text-align:center;'>
<td style='border:1px solid #888; padding:4px 8px; text-align:center;'>$($item.IP)</td>
<td style='border:1px solid #888; padding:4px 8px; text-align:center;'>$($item.Description)</td>
</tr>"
   }
   $TablesHtml += "</table>"
}
# Creating Email Body
$Body = @"
<h2 style='color:red;'>*** AUTOMATED ALERT ***</h2>
<p>The following IP addresses are currently unreachable. Kindly verify the network connection of the respective assets/devices:</p>
$TablesHtml
<p><b>Time:</b> $(Get-Date)</p>
"@
# Sending the Email
Send-MailMessage -From $From -To $To -Subject $Subject -Body $Body `
   -SmtpServer $SMTPServer -BodyAsHtml
Write-Host "Alert sent." -ForegroundColor Green