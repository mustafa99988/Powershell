#Create and export encrypted credentials for Hyper-V Cluster Health script
$User = "username" #Add your username 
$Password = "password" | ConvertTo-SecureString -AsPlainText -Force
$Cred = New-Object System.Management.Automation.PSCredential($User, $Password)
$Cred | Export-Clixml "C:\Scripts\HyperVClusterHealth\encryption.xml"