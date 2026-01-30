# Script to remove user profiles larger than a specified size threshold
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# If not running as admin, relaunch with admin credentials
$IsAdmin = ([Security.Principal.WindowsPrincipal] `
   [Security.Principal.WindowsIdentity]::GetCurrent()
).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
   $Cred = Get-Credential -Message "Enter Administrator credentials to run profile cleanup"
   Start-Process powershell.exe `
       -Credential $Cred `
       -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" `
       -WindowStyle Normal
   exit
}
# ======================
# Configuration
# ======================
$SizeThresholdGB = 10 # Profiles larger than this size (in GB) will be removed change as needed
$SizeThresholdBytes = $SizeThresholdGB * 1GB
$ExcludedProfiles = @(
   "Administrator",
   "Default",
   "Default User",
   "Public",
   "All Users"
)
Write-Host "Running as Administrator on $env:COMPUTERNAME" -ForegroundColor Cyan
# ======================
# Profile Removal
# ======================
$Profiles = Get-CimInstance Win32_UserProfile |
   Where-Object {
       $_.LocalPath -like "C:\Users\*" -and
       -not $_.Special -and
       ($ExcludedProfiles -notcontains (Split-Path $_.LocalPath -Leaf))
   }
foreach ($Profile in $Profiles) {
   $UserName = Split-Path $Profile.LocalPath -Leaf
   $ProfilePath = $Profile.LocalPath
   if (Test-Path $ProfilePath) {
       $Size = (Get-ChildItem $ProfilePath -Recurse -Force -ErrorAction SilentlyContinue |
               Measure-Object Length -Sum).Sum
       $SizeGB = [Math]::Round($Size / 1GB, 2)
       if ($Size -gt $SizeThresholdBytes) {
           Write-Host "Removing profile: $UserName ($SizeGB GB)" -ForegroundColor Yellow
           try {
               # Proper profile removal
               $Profile | Remove-CimInstance
               # Ensure folder cleanup
               Remove-Item $ProfilePath -Recurse -Force -ErrorAction SilentlyContinue
               Write-Host "✔ Profile $UserName removed successfully" -ForegroundColor Green
           }
           catch {
               Write-Host "✖ Failed to remove $UserName : $_" -ForegroundColor Red
           }
       }
   }
}
Write-Host "Profile Removal completed." -ForegroundColor Cyan