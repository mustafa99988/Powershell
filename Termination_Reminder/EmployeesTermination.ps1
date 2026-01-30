# Script to send termination reminders for employees whose last working day is today
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
$CsvPath = "C:\Scripts\Termination_Reminder\employees.csv"
if (!(Test-Path $CsvPath)) {
   Write-Host "CSV not found. Run AddEmployee.ps1 to add employees."
   exit
}
$Employees = Import-Csv $CsvPath
$Today = (Get-Date).Date
# SMTP settings
$From = "noreply@yourdomain.com"
$To = "IT-TEAM@yourdomain.com"
$SMTPServer = "smtp.yourdomain.com"
# Array to hold employees to keep
$UpdatedList = @()
foreach ($Emp in $Employees) {
   $GID = $Emp.GID
   $LWD = $Emp.LastWorkingDay
   try {
       $LWDDate = [datetime]::ParseExact($LWD,"dd-MM-yyyy",$null)
   } catch {
       Write-Host "Invalid date format for $GID. Skipping." -ForegroundColor Red
       continue
   }
   if ($Today -eq $LWDDate.Date) {
       # Email subject
       $LWD_DateOnly = $LWDDate.ToString("dd-MM-yyyy")
       $Subject = "Last Working Day Reminder"
       # HTML email
       $Body = @"
<html>
<head>
<style>
body { font-family: Arial; font-size: 14px; }
.container { padding: 15px; border: 1px solid #e0e0e0; border-radius: 6px; }
.header { font-size: 18px; font-weight: bold; margin-bottom: 10px; color: #ff0000; }
</style>
</head>
<body>
<div class="container">
<div class="header">*** Last Working Day Reminder ***</div>
<p>Dear IT Team,<br><br>
Today is the <b>Last Working Day</b> of the following employee:</p>
<table style="border-collapse: collapse;">
<tr><td><b>Employee GID:</b></td><td>$GID</td></tr>
<tr><td><b>Last Working Day:&nbsp</b></td><td>$LWD_DateOnly</td></tr>
</table>
<br>
<p>Please raise a termination request through sharepoint and remove the access from all systems immediately.</p>
<br>
Regards,<br>
IT Department
</div>
</body>
</html>
"@
       Send-MailMessage -From $From -To $To -Subject $Subject -Body $Body -BodyAsHtml `
           -SmtpServer $SMTPServer
       Write-Host "Reminder sent & entry removed: $GID" -ForegroundColor Green
   }
   else {
       # Keep employee in CSV
       $UpdatedList += $Emp
   }
}
# Write updated CSV (removes finished employees)
$UpdatedList | Export-Csv $CsvPath -NoTypeInformation -Encoding UTF8