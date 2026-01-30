# Script to remove UkLog.dat file from Micros Workstations
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# CONFIGURATION
# ============================
# List of Micros Workstation – one workstation per line
$MicrosList = "C:\Scripts\Micros_UkLog_Removal\Micros.txt"
# File path to check on remote machines
$TargetFile = "C$\UkLog.dat"     # Change as needed
# Log file
$LogFile = "C:\Scripts\Micros_UkLog_Removal\FileCleanupLog.txt"
# ============================
# Log Cleanup
# ============================
"===== File Cleanup Run: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =====" |
   Out-File -FilePath $LogFile -Encoding UTF8
# Load workstations names
$Computers = Get-Content $MicrosList
foreach ($Computer in $Computers) {
   $RemotePath = "\\$Computer\$TargetFile"
   try {
       if (Test-Path $RemotePath) {
           Remove-Item $RemotePath -Force
           Add-Content $LogFile "[$Computer] File FOUND and DELETED: $TargetFile"
       }
       else {
           Add-Content $LogFile "[$Computer] File NOT found."
       }
   }
   catch {
       Add-Content $LogFile "[$Computer] ERROR: $($_.Exception.Message)"
   }
}
Add-Content -Path $LogFile -Value "`n"