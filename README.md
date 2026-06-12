# IT Help Desk Automation Toolkit

## Overview

A collection of PowerShell scripts designed to automate common IT Help Desk and System Administration tasks.

This toolkit helps reduce manual work by automating:

- System Information Collection
- PC Health Checks
- Temporary Files Cleanup
- User Provisioning
- Logging and Reporting

---

## Project Structure

IT-Automation-Scripts/

├── Scripts/

├── Input/

├── Reports/

├── Logs/

└── README.md

---

## Features

### System Info Report

Collects:

- Computer Name
- Operating System
- CPU Information
- RAM Information
- Disk Usage
- Top Running Processes

### PC Health Check

Checks:

- Network Connectivity
- Running Services
- Disk Status

### Temp Files Cleanup

Cleans:

- Windows Temp Folder
- User Temp Folder
- Recycle Bin

### User Account Creator

Imports users from CSV file and creates user accounts.

---

## Technologies Used

- PowerShell 5.1 / 7
- Windows Administration
- Active Directory
- CSV Processing
- Logging
- Reporting

---

## How To Run

Open PowerShell as Administrator:

```powershell
cd Scripts
.\IT-Toolkit.ps1