[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing

# Configuration
$SourcePath = 'C:\temp\png_bak'
$WorkPath = 'C:\temp\PNG_Final_Output'
$FileExtension = '*.png'
# 定义四个时间段 (StartTime/EndTime 逻辑需要重构)
$TimeRanges = @(
    @{Start = Get-Date '2025-11-19 09:30:00'; End = Get-Date '2025-11-19 12:00:00'},
    @{Start = Get-Date '2025-11-19 14:30:00'; End = Get-Date '2025-11-19 18:00:00'},
    @{Start = Get-Date '2025-11-23 09:30:00'; End = Get-Date '2025-11-23 12:00:00'},
    @{Start = Get-Date '2025-11-23 14:30:00'; End = Get-Date '2025-11-23 18:00:00'}
)
$CropTopPixels = 60

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "PNG Extract, Crop and Time Modify Process (Simplified Mode)" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Find PNG files (Simplified: Directly process all found PNGs)
Write-Host "STEP 1: Scanning for PNG files in $SourcePath recursively..." -ForegroundColor Yellow
$pngFiles = @(Get-ChildItem -Path $SourcePath -Filter $FileExtension -Recurse -File -ErrorAction SilentlyContinue)
Write-Host "  Found total PNG files to process: $($pngFiles.Count)" -ForegroundColor Green
Write-Host ""

if ($pngFiles.Count -eq 0) {
    Write-Host "No PNG files found in the source path. Exiting." -ForegroundColor Red
    exit 1
}

# Step 2: Create working directory
Write-Host "STEP 2: Preparing working directory..." -ForegroundColor Yellow
if (Test-Path $WorkPath) { Remove-Item $WorkPath -Recurse -Force }
New-Item -ItemType Directory -Path $WorkPath | Out-Null
Write-Host "  Output directory: $WorkPath" -ForegroundColor Green
Write-Host ""

# Step 3: Copy and Crop
Write-Host "STEP 3: Copying and cropping PNG files..." -ForegroundColor Yellow
$copiedCount = 0
$croppedCount = 0
$failedCount = 0

foreach ($file in $pngFiles) {
    try {
        $destPath = Join-Path $WorkPath $file.Name
        $tempPath = Join-Path $WorkPath "temp_$($file.Name)"
        
        Copy-Item -Path $file.FullName -Destination $tempPath -Force
        
        $image = [System.Drawing.Image]::FromFile($tempPath)
        $origW = $image.Width
        $origH = $image.Height
        
        $newW = $origW
        $newH = $origH - $CropTopPixels
        
        if ($newH -gt 0) {
            $croppedBitmap = New-Object System.Drawing.Bitmap($newW, $newH)
            $graphics = [System.Drawing.Graphics]::FromImage($croppedBitmap)
            
            $srcRect = New-Object System.Drawing.Rectangle(0, $CropTopPixels, $newW, $newH)
            $dstRect = New-Object System.Drawing.Rectangle(0, 0, $newW, $newH)
            $graphics.DrawImage($image, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
            
            $croppedBitmap.Save($destPath, [System.Drawing.Imaging.ImageFormat]::Png)
            $graphics.Dispose()
            $croppedBitmap.Dispose()
            $croppedCount++
        } else {
            Copy-Item -Path $tempPath -Destination $destPath -Force
        }
        
        $image.Dispose()
        Remove-Item $tempPath -Force
        
        $copiedCount++
        Write-Host "  [OK] $($file.Name) - $origW x $origH -> $newW x $newH" -ForegroundColor Green
    }
    catch {
        $failedCount++
        Write-Host "  [FAIL] $($file.Name). Error: $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "  Processed: $copiedCount, Cropped: $croppedCount, Failed: $failedCount" -ForegroundColor Cyan
Write-Host ""

# Step 4: Modify timestamps (Sequential distribution across 4 time ranges)
Write-Host "STEP 4: Modifying file timestamps sequentially across 4 ranges..." -ForegroundColor Yellow
$workingFiles = @(Get-ChildItem -Path $WorkPath -Filter '*.png' -File)
$modCount = 0
$totalFiles = $workingFiles.Count
$filesPerRange = [math]::Ceiling($totalFiles / $TimeRanges.Count)
$fileIndex = 0

foreach ($range in $TimeRanges) {
    $rangeStart = $range.Start
    $rangeEnd = $range.End
    $rangeDurationSeconds = ($rangeEnd - $rangeStart).TotalSeconds

    Write-Host "  Processing Range: $($rangeStart.ToString('MM-dd HH:mm:ss')) to $($rangeEnd.ToString('MM-dd HH:mm:ss'))" -ForegroundColor Yellow
    
    # Determine the slice of files that fall into this range
    $filesToProcess = $workingFiles | Where-Object { $_.CreationTime -lt $rangeStart -and $_.CreationTime -gt $rangeEnd } | Select-Object -First $filesPerRange
    
    # NOTE: Since we haven't set the time yet, we process files sequentially based on $fileIndex
    $startIndex = $fileIndex
    $endIndex = [math]::Min($fileIndex + $filesPerRange - 1, $totalFiles - 1)

    for ($i = $startIndex; $i -le $endIndex; $i++) {
        $file = $workingFiles[$i]
        try {
            $randSecs = Get-Random -Minimum 0 -Maximum ([int]$rangeDurationSeconds)
            $newTime = $rangeStart.AddSeconds($randSecs)
            
            $fileItem = Get-Item -LiteralPath $file.FullName
            $fileItem.CreationTime = $newTime
            $fileItem.LastWriteTime = $newTime
            
            $modCount++
            Write-Host "  [OK] $($file.Name) -> $($newTime.ToString('yyyy-MM-dd HH:mm:ss.fff')) (Range $($($TimeRanges.IndexOf($range) + 1)))" -ForegroundColor Green
        }
        catch {
            Write-Host "  [FAIL] $($file.Name)" -ForegroundColor Red
        }
        $fileIndex++
    }
}

Write-Host ""

# Final Summary
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "PROCESS COMPLETE!" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Summary:" -ForegroundColor Yellow
Write-Host "  Source directory: $SourcePath" -ForegroundColor Cyan
Write-Host "  Total files scanned: $($pngFiles.Count)"
Write-Host "  Successfully copied/cropped: $copiedCount"
Write-Host "  Timestamps modified: $modCount"
Write-Host "  Output directory: $WorkPath" -ForegroundColor Cyan
Write-Host ""
Write-Host "Output files (showing first 10):" -ForegroundColor Yellow
Get-ChildItem $WorkPath -Filter '*.png' | Select-Object @{N="Name";E={$_.Name}}, @{N="Size(KB)";E={[math]::Round($_.Length/1KB,2)}}, @{N="CreationTime";E={$_.CreationTime.ToString('yyyy-MM-dd HH:mm:ss.fff')}}, @{N="LastWriteTime";E={$_.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss.fff')}} | Format-Table -AutoSize
Write-Host "==========================================================" -ForegroundColor Green
