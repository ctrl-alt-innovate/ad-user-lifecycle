<#
.SYNOPSIS
    Automates Active Directory user onboarding and offboarding from a CSV file.
.DESCRIPTION
    Reads user records from a CSV file and provisions new accounts in Corporate_Users
    (assigning role-based security groups) or offboards existing accounts by disabling
    them, removing group memberships, and moving them to Disabled_Users.
.PARAMETER CsvPath
    Path to the CSV file containing FirstName, LastName, Department, Title, GroupName, and Action.
.EXAMPLE
    .\Manage-LabUsers.ps1 -CsvPath .\users.csv
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true)]
    [string]$CsvPath,

    [string]$DomainRoot = "DC=lab,DC=local",
    [string]$CorporateOU = "OU=Corporate_Users,DC=lab,DC=local",
    [string]$DisabledOU = "OU=Disabled_Users,DC=lab,DC=local",
    [string]$DefaultPassword = "LabPass123!"
)

Import-Module ActiveDirectory -ErrorAction Stop

if (-not (Test-Path -Path $CsvPath)) {
    throw "CSV file not found at path: $CsvPath"
}

$Users = Import-Csv -Path $CsvPath

foreach ($User in $Users) {
    if ([string]::IsNullOrWhiteSpace($User.FirstName) -or [string]::IsNullOrWhiteSpace($User.LastName)) {
        Write-Warning "[SKIPPED] Row missing FirstName or LastName."
        continue
    }

    $First = $User.FirstName.Trim()
    $Last  = $User.LastName.Trim()
    $SamAccountName = ("{0}{1}" -f $First.Substring(0, 1), $Last).ToLower()
    $UserPrincipalName = "$SamAccountName@lab.local"
    $DisplayName = "$First $Last"
    $Action = if ($User.Action) { $User.Action.Trim() } else { "" }

    switch ($Action) {
        "Onboard" {
            try {
                $ExistingUser = Get-ADUser -Filter "SamAccountName -eq '$SamAccountName'" -ErrorAction SilentlyContinue

                if (-not $ExistingUser) {
                    $SecurePassword = ConvertTo-SecureString $DefaultPassword -AsPlainText -Force

                    $NewUserParams = @{
                        Name                  = $DisplayName
                        GivenName             = $First
                        Surname               = $Last
                        SamAccountName        = $SamAccountName
                        UserPrincipalName     = $UserPrincipalName
                        DisplayName           = $DisplayName
                        Department            = if ($User.Department) { $User.Department.Trim() } else { $null }
                        Title                 = if ($User.Title) { $User.Title.Trim() } else { $null }
                        Path                  = $CorporateOU
                        AccountPassword       = $SecurePassword
                        Enabled               = $true
                        ChangePasswordAtLogon = $true
                    }

                    New-ADUser @NewUserParams -ErrorAction Stop
                    Write-Output "[ONBOARDED] Created $DisplayName ($SamAccountName) in $CorporateOU"
                }
                else {
                    Write-Output "[EXISTS] $DisplayName ($SamAccountName) already exists; verifying group membership."
                }

                if (-not [string]::IsNullOrWhiteSpace($User.GroupName)) {
                    $GroupName = $User.GroupName.Trim()
                    Add-ADGroupMember -Identity $GroupName -Members $SamAccountName -ErrorAction Stop
                    Write-Output "[GROUP] Added $SamAccountName to $GroupName"
                }
            }
            catch {
                Write-Error "[ERROR] Failed to onboard $DisplayName ($SamAccountName): $_"
            }
        }

        "Offboard" {
            try {
                $TargetUser = Get-ADUser -Identity $SamAccountName -Properties MemberOf -ErrorAction Stop

                Disable-ADAccount -Identity $TargetUser -ErrorAction Stop

                foreach ($GroupDN in $TargetUser.MemberOf) {
                    Remove-ADGroupMember -Identity $GroupDN -Members $TargetUser -Confirm:$false -ErrorAction Stop
                }

                if ($TargetUser.DistinguishedName -notlike "*$DisabledOU") {
                    Move-ADObject -Identity $TargetUser.DistinguishedName -TargetPath $DisabledOU -ErrorAction Stop
                }

                Write-Output "[OFFBOARDED] Disabled $DisplayName ($SamAccountName), removed groups, and moved to $DisabledOU"
            }
            catch [Microsoft.ActiveDirectory.Management.ADIdentityNotFoundException] {
                Write-Warning "[SKIPPED] User not found for offboarding: $SamAccountName"
            }
            catch {
                Write-Error "[ERROR] Failed to offboard $DisplayName ($SamAccountName): $_"
            }
        }

        default {
            Write-Warning "[IGNORED] Unknown or blank Action '$Action' for $DisplayName"
        }
    }
}