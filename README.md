@'
# Active Directory User Lifecycle Automation (`ad-user-lifecycle`)

A PowerShell automation project built on a **Windows Server 2025 Domain Controller (`DC01` / `lab.local`)** that automates Active Directory user onboarding and offboarding from a structured CSV file.

## Overview

Manual user provisioning and deprovisioning in Active Directory is repetitive and prone to human error (such as forgetting to strip security groups or move terminated accounts out of active OUs). This project automates the full lifecycle using PowerShell (`manage-ad-users.ps1`) and a CSV input file (`users.csv`), with built-in idempotency checks and error handling.

## Lab Environment & Architecture

* **Domain Controller:** Windows Server 2025 (`DC01`) running in VirtualBox
* **Active Directory Domain:** `lab.local` (`DC=lab,DC=local`)
* **Organizational Units (OUs):**
  * `OU=Corporate_Users,DC=lab,DC=local` — Active employee accounts
  * `OU=Disabled_Users,DC=lab,DC=local` — Deprovisioned/disabled user accounts
  * `OU=Security_Groups,DC=lab,DC=local` — Role-based security groups (e.g., `GRP_IT`)
* **Tooling:** PowerShell (`ActiveDirectory` module), Active Directory Users and Computers (`dsa.msc`), Git & GitHub

## Features

* **Automated Onboarding (`Action = Onboard`):**
  * Generates standardized `SamAccountName` (`firstinitial + lastname`, e.g., `mlin`) and `UserPrincipalName` (`mlin@lab.local`).
  * Checks whether the account already exists before creating it so repeated runs do not throw duplicate-object errors.
  * Creates the user inside `Corporate_Users` with `Department`, `Title`, `Enabled = $true`, and `ChangePasswordAtLogon = $true`.
  * Assigns the user to their designated security group (e.g., `GRP_IT`).
* **Automated Offboarding (`Action = Offboard`):**
  * Disables the Active Directory account immediately (`Disable-ADAccount`).
  * Enumerates and removes all group memberships (`MemberOf`) without interactive prompts.
  * Moves the disabled account into `OU=Disabled_Users,DC=lab,DC=local`.
* **Error Handling & Input Validation:**
  * Validates CSV path and required name fields prior to processing.
  * Wraps onboarding and offboarding actions in `try/catch` blocks so a single bad record logs an error without crashing the rest of the batch.

## Project Structure

~~~text
ad-user-lifecycle/
├── manage-ad-users.ps1   # Main PowerShell lifecycle automation script
├── users.csv             # Sample HR/ticket CSV input for onboarding & offboarding
└── README.md             # Project documentation
~~~

## Sample `users.csv` Format

~~~csv
FirstName,LastName,Department,Title,GroupName,Action
Maya,Lin,IT,Help Desk Tech,GRP_IT,Onboard
Devon,Brooks,IT,Systems Analyst,GRP_IT,Onboard
Devon,Brooks,IT,Systems Analyst,GRP_IT,Offboard
~~~

## How to Run

1. Open an elevated **PowerShell** session on the Domain Controller (`DC01`).
2. Navigate to the project folder:
   ~~~powershell
   cd C:\Lab\ad-user-lifecycle
   ~~~
3. Run the script against your CSV file:
   ~~~powershell
   .\manage-ad-users.ps1 -CsvPath .\users.csv
   ~~~
4. Verify the results in Active Directory via PowerShell:
   ~~~powershell
   Get-ADUser -Identity mlin -Properties Enabled, Department, Title, MemberOf
   Get-ADUser -Identity dbrooks -Properties Enabled, DistinguishedName, MemberOf
   ~~~

## Console Output

~~~text
C:\Lab\ad-user-lifecycle> .\manage-ad-users.ps1 -CsvPath .\users.csv
[ONBOARDED] Created Maya Lin (mlin) in OU=Corporate_Users,DC=lab,DC=local
[GROUP] Added mlin to GRP_IT
[ONBOARDED] Created Devon Brooks (dbrooks) in OU=Corporate_Users,DC=lab,DC=local
[OFFBOARDED] Disabled Devon Brooks (dbrooks), removed groups, and moved to OU=Disabled_Users,DC=lab,DC=local

C:\Lab\ad-user-lifecycle> Get-ADUser -Identity mlin -Properties Enabled, Department, Title, MemberOf

Department        : IT
DistinguishedName : CN=Maya Lin,OU=Corporate_Users,DC=lab,DC=local
Enabled           : True
GivenName         : Maya
MemberOf          : {CN=GRP_IT,OU=Security_Groups,DC=lab,DC=local}
Name              : Maya Lin
ObjectClass       : user
ObjectGUID        : 3f559611-af42-4cfd-aa8e-85a2e6d8a1cd
SamAccountName    : mlin
SID               : S-1-5-21-442892452-2314489418-3654759865-1104
Surname           : Lin
Title             : Help Desk Tech
UserPrincipalName : mlin@lab.local
~~~

## Troubleshooting & Lessons Learned

* **Idempotent Reruns:** Querying `Get-ADUser` before calling `New-ADUser` prevents duplicate account failures when re-running the script after updating `users.csv`.
* **Non-Interactive Group Removal:** Using `-Confirm:$false` on `Remove-ADGroupMember` ensures offboarding runs cleanly in automated batches without hanging on confirmation prompts.
* **Parameter Splatting:** Passing user creation attributes via a hashtable (`@NewUserParams`) keeps `New-ADUser` readable and easy to extend with additional AD fields.
