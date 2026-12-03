Set-Location 'C:\scripts\Clinical-Task-Workbench'

git fetch origin
git switch main
git pull --ff-only origin main

# Verify the release commit
git rev-parse HEAD

# Create the release tag only if HEAD matches:
# c1aec0d242773544eca109c1160e18831205b102

git tag -a v1.6.1 c1aec0d242773544eca109c1160e18831205b102 -m "Clinical Task Workbench v1.6.1 - Reliability and Diagnostics"

git push origin v1.6.1
