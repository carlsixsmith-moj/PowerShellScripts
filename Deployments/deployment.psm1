function Get-AppSettingsPath {
    param( 
        [string]$DeploymentTarget 
    ) 

    $folder = "c:\inetpub\$DeploymentTarget"

    if (-not (Test-Path $folder)) { 
        throw "Directory not found: $folder" 
    } 
    return (Join-Path -Path "c:\inetpub\$DeploymentTarget" -ChildPath "appsettings.json")
}

function Set-AppVersion { 
    param( 
        [string]$DeploymentTarget, 
        [Parameter(Mandatory = $true)] 
        [string]$Version ) 
        
    $filePath = Get-AppSettingsPath -DeploymentTarget $DeploymentTarget 
    
    if (-not (Test-Path $filePath)) { 
        throw "File not found: $filePath" 
    } 
    
    try { 
        $json = Get-Content -Path $filePath -Raw | ConvertFrom-Json 
        
        if ($json.AppConfigurationSettings) { 
            $json.AppConfigurationSettings.Version = $Version 
        } 
        else { 
            throw "AppConfigurationSettings section not found in JSON." 
        }
        
        
        $json | ConvertTo-Json -Depth 20 -Compress:$false | Set-Content -Path $filePath -Encoding UTF8 
        
        Write-Host "Updated version to '$Version'" -ForegroundColor Green 
    } catch { 
        throw "Failed to update JSON file: $($_.Exception.Message)" } 
}

function Verify-AppVersion { 
    param( 
        [string]$DeploymentTarget 
    ) 
    
    $filePath = Get-AppSettingsPath -DeploymentTarget $DeploymentTarget 
    
    try { 
        $json = Get-Content -Path $filePath -Raw | ConvertFrom-Json 
        Write-Host "Verification:" -ForegroundColor Yellow 
        
        if ($json.AppConfigurationSettings) { 
            Write-Host "AppConfigurationSettings.Version: $($json.AppConfigurationSettings.Version)" -ForegroundColor Cyan
        } 
    } 
    catch { 
        Write-Warning "Could not verify updates"
    }
}

function Deploy-Cats{
    param(
        [Parameter(Mandatory=$true)]
        [string]$DeploymentTarget 
    )

    Write-Host "Deploying to $DeploymentTarget" -ForegroundColor Green
    Write-Host "Getting latest zip file to process ..." -ForegroundColor Green

    $ZipFile = Get-ChildItem -Path "c:\deployments\" -Filter "*.zip" | Sort-Object LastWriteTime -Descending | Select-Object -First 1

    if (-not $ZipFile) {
        Write-Error "No zip files found in c:\deployments\"
        return
    }

    Write-Host "Using zip file: $($ZipFile.FullName)" -ForegroundColor Green
    $Version = $ZipFile.BaseName
    Write-Host "Extracted version: $Version" -ForegroundColor Yellow

    Write-Host "Clearing existing deployments ..." -ForegroundColor Yellow
    Get-ChildItem -Directory | Remove-Item -Recurse -Force

    Write-Host "Extracting zip file to c:\deployments\cats\ ..." -ForegroundColor Green
    Expand-Archive -Path $ZipFile.FullName -DestinationPath c:\deployments\cats\ -Force

    Write-Host "Stopping App Pool: $AppPool" -ForegroundColor Green
    Stop-WebAppPool -Name $DeploymentTarget -ErrorAction Ignore

    Write-Host "robocopying files to $DeploymentTarget ..." -ForegroundColor Green
    RoboCopy "c:\deployments\cats\artifacts\Server.UI\" "c:\inetpub\$DeploymentTarget" /MIR  

    Set-AppVersion -DeploymentTarget $DeploymentTarget -Version $Version
    Verify-AppVersion -DeploymentTarget $DeploymentTarget

    Write-Host "Starting App Pool: $AppPool" -ForegroundColor Green
    Start-WebAppPool -Name $DeploymentTarget
}