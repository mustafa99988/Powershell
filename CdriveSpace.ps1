# Script to get the C drive space of workstations and send an email report
# Create a text file named "Computers.txt" in C:\Scripts\ with the list of computer names (one per line)
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
$ComputersFile = "C:\Scripts\Computers.txt" # Ensure this file exists and contains one computer name per line
$from = "noreply@yourdomain.com"
$to = "IT-TEAM@yourdomain.com" 
$Subject = "C Drive Utilization"
$smtpserver = "smtp.yourdomain.com"
$credential = Get-Credential -Message "Enter your wAccount credentials"
$thresholdPercent = 10

# Check if the computers file exists
if (-not (Test-Path $ComputersFile)) {
    Write-Host "Error: The file '$ComputersFile' was not found." -ForegroundColor Red
    exit
}

# Read computer names from the file
$ComputerNames = Get-Content $ComputersFile

# Create an empty array to store the results
$DiskSpaceReport = @()

# Loop through each computer and retrieve disk space information
foreach ($Computer in $ComputerNames) {
    Write-Host "Checking disk space on $Computer..."

    try {
        $DiskInfo = Get-WmiObject -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ComputerName $Computer -ErrorAction Stop -Credential $credential

        if ($DiskInfo) {
            $TotalSizeGB = [Math]::Round($DiskInfo.Size / 1GB, 2)
            $FreeSpaceGB = [Math]::Round($DiskInfo.FreeSpace / 1GB, 2)
            $UsedSpaceGB = $TotalSizeGB - $FreeSpaceGB
            $FreeSpacePercent = [Math]::Round(($DiskInfo.FreeSpace / $DiskInfo.Size) * 100, 2)

            $DiskSpaceReport += [PSCustomObject]@{
                ComputerName       = $Computer
                DriveLetter        = $DiskInfo.DeviceID
                TotalSizeGB        = $TotalSizeGB
                FreeSpaceGB        = $FreeSpaceGB
                UsedSpaceGB        = $UsedSpaceGB
                FreeSpacePercent   = $FreeSpacePercent
            }
        } else {
            $DiskSpaceReport += [PSCustomObject]@{
                ComputerName       = $Computer
                DriveLetter        = "C:"
                TotalSizeGB        = "N/A"
                FreeSpaceGB        = "N/A"
                UsedSpaceGB        = "N/A"
                FreeSpacePercent   = "N/A"
                Status             = "Drive C: not found"
            }
        }
    }
    catch {
        $DiskSpaceReport += [PSCustomObject]@{
            ComputerName       = $Computer
            DriveLetter        = "C:"
            TotalSizeGB        = "N/A"
            FreeSpaceGB        = "N/A"
            UsedSpaceGB        = "N/A"
            FreeSpacePercent   = "N/A"
            Status             = $_.Exception.Message
        }
    }
}

$htmlBody = @"
<style>
table {
    border-collapse: collapse;
    width: 60%;
    font-family: Arial, Helvetica, sans-serif;
}
th, td {
    border: 1px solid #ddd;
    padding: 8px;
    text-align: left;
}
tr:nth-child(even){background-color: #f2f2f2;}
th {
    background-color: #4CAF50;
    color: white;
}
.low-space {
    background-color: #f44336; /* Red for low space alerts */
    color: white;
}
</style>
<h3>Workstations Disk Space Utilization</h3>
<table>
    <tr>
        <th>Computer Name </th>
        <th>Drive Letter</th>
        <th>Total Capacity (GB)</th>
        <th>Free Space (GB)</th>
        <th>Free Space (%)</th>
    </tr>
"@

foreach ($row in $DiskSpaceReport) {
    $htmlBody += "<tr>"
    # Highlight row in red if free space percentage is below threshold
    if ($row.FreeSpacePercent -ne "Connection Failed" -and $row.FreeSpacePercent -lt $thresholdPercent) {
        $htmlBody += "<td class='low-space'>$($row.'ComputerName')</td>"
        $htmlBody += "<td class='low-space'>$($row.'DriveLetter')</td>"
        $htmlBody += "<td class='low-space'>$($row.'TotalSizeGB')</td>"
        $htmlBody += "<td class='low-space'>$($row.'FreeSpaceGB')</td>"
        $htmlBody += "<td class='low-space'>$($row.'FreeSpacePercent')</td>"
    } else {
        $htmlBody += "<td>$($row.'ComputerName')</td>"
        $htmlBody += "<td>$($row.'DriveLetter')</td>"
        $htmlBody += "<td>$($row.'TotalSizeGB')</td>"
        $htmlBody += "<td>$($row.'FreeSpaceGB')</td>"
        $htmlBody += "<td>$($row.'FreeSpacePercent')</td>"
    }
    $htmlBody += "</tr>"
}

$htmlBody += "</table>"

# Display the report in the console
$DiskSpaceReport | Format-Table -AutoSize


$mailParams = @{
    To = $to
    From = $from
    Subject = $subject
    SmtpServer = $smtpserver
    Body = $htmlBody
    BodyAsHtml = $true
}

Send-MailMessage @mailParams


Write-Host "`nDrive C space report has been sent to $to" -ForegroundColor Green