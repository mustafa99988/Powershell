# A GUI script to add employees to a CSV file for termination reminders
# ==========================================================
# Created by: Moustafa Mohamed
# Linkedin: https://www.linkedin.com/in/moustafa-mahmoud-7552b7b9
# ==========================================================
# AddEmployee.ps1
Add-Type -AssemblyName PresentationFramework
$CsvPath = Join-Path $PSScriptRoot "employees.csv"
# Ensure CSV exists
if (!(Test-Path $CsvPath)) {
   "GID,LastWorkingDay" | Out-File -FilePath $CsvPath -Encoding UTF8
}
# Build window
$Window = New-Object System.Windows.Window
$Window.Title = "Add Employee"
$Window.Height = 220
$Window.Width = 380
$Window.WindowStartupLocation = "CenterScreen"
$Grid = New-Object System.Windows.Controls.Grid
$Grid.Margin = "10"
$Window.Content = $Grid
for ($i=0; $i -lt 4; $i++) {
   $r = New-Object System.Windows.Controls.RowDefinition
   $r.Height = "*"
   $Grid.RowDefinitions.Add($r)
}
for ($i=0; $i -lt 2; $i++) {
   $c = New-Object System.Windows.Controls.ColumnDefinition
   $c.Width = "*"
   $Grid.ColumnDefinitions.Add($c)
}
# Controls
$LblGID = New-Object System.Windows.Controls.Label
$LblGID.Content = "Employee GID:"
$Grid.AddChild($LblGID)
[System.Windows.Controls.Grid]::SetRow($LblGID,0)
[System.Windows.Controls.Grid]::SetColumn($LblGID,0)
$TxtGID = New-Object System.Windows.Controls.TextBox
$Grid.AddChild($TxtGID)
[System.Windows.Controls.Grid]::SetRow($TxtGID,0)
[System.Windows.Controls.Grid]::SetColumn($TxtGID,1)
$LblLWD = New-Object System.Windows.Controls.Label
$LblLWD.Content = "Last Working Day (DD-MM-YY):"
$Grid.AddChild($LblLWD)
[System.Windows.Controls.Grid]::SetRow($LblLWD,1)
[System.Windows.Controls.Grid]::SetColumn($LblLWD,0)
$TxtLWD = New-Object System.Windows.Controls.TextBox
$Grid.AddChild($TxtLWD)
[System.Windows.Controls.Grid]::SetRow($TxtLWD,1)
[System.Windows.Controls.Grid]::SetColumn($TxtLWD,1)
$BtnAdd = New-Object System.Windows.Controls.Button
$BtnAdd.Content = "Add Employee"
$BtnAdd.Height = 36
$BtnAdd.Margin = "0,10,0,0"
$BtnAdd.HorizontalAlignment = "Center"
$Grid.AddChild($BtnAdd)
[System.Windows.Controls.Grid]::SetRow($BtnAdd,2)
[System.Windows.Controls.Grid]::SetColumnSpan($BtnAdd,2)
# On click
$BtnAdd.Add_Click({
   $GID = $TxtGID.Text.Trim()
   $LWD = $TxtLWD.Text.Trim()
   if (-not $GID -or -not $LWD) {
       [System.Windows.MessageBox]::Show("All fields are required.","Validation",[System.Windows.MessageBoxButton]::OK,[System.Windows.MessageBoxImage]::Warning)
       return
   }
   # date validation
   try {
       $Parsed = [datetime]::ParseExact($LWD, "dd-MM-yyyy", $null)
   } catch {
       [System.Windows.MessageBox]::Show("Invalid date format. Use DD-MM-YYYY.","Validation",[System.Windows.MessageBoxButton]::OK,[System.Windows.MessageBoxImage]::Warning)
       return
   }
   # Import as array to avoid op_Addition error
   $Rows = @(Import-Csv -Path $CsvPath)
   # Check duplicate
   if ($Rows | Where-Object { $_.GID -eq $GID }) {
       [System.Windows.MessageBox]::Show("This GID already exists in the CSV.","Duplicate",[System.Windows.MessageBoxButton]::OK,[System.Windows.MessageBoxImage]::Warning)
       return
   }
   $New = [PSCustomObject]@{
       GID = $GID
       LastWorkingDay = $Parsed.ToString("dd-MM-yyyy")
   }
   $All = $Rows + $New
   $All | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
   [System.Windows.MessageBox]::Show("Employee Added Successfully!","Success",[System.Windows.MessageBoxButton]::OK,[System.Windows.MessageBoxImage]::Information)
   $Window.Close()
})
$Window.ShowDialog() | Out-Null