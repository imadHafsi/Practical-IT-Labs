# LionraForge - Daily Disk Space Report

$ReportPath = "C:\LionraForge\Reports\DiskSpaceReport.csv"

$DiskReport = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
    Select-Object `
        @{Name="ComputerName";Expression={$env:COMPUTERNAME}},
        @{Name="Timestamp";Expression={Get-Date -Format "yyyy-MM-dd HH:mm:ss"}},
        DeviceID,
        @{Name="TotalGB";Expression={[math]::Round($_.Size / 1GB, 2)}},
        @{Name="FreeGB";Expression={[math]::Round($_.FreeSpace / 1GB, 2)}},
        @{Name="FreePercent";Expression={[math]::Round(($_.FreeSpace / $_.Size) * 100, 2)}}

$DiskReport | Export-Csv -Path $ReportPath -NoTypeInformation -Append
