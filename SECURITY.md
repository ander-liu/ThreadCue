# Security policy

## Reporting a vulnerability

Please report suspected vulnerabilities privately. Keep details of unresolved vulnerabilities out of public issues, pull requests, and discussions.

If **Report a vulnerability** is available in the repository's **Security** tab, use it to send a private report. Otherwise, use a private channel provided by a maintainer. If you can't find one, open an issue asking how to contact a maintainer privately. Leave out the details of the vulnerability.

Include the ThreadCue and macOS versions, the affected feature, the potential impact, and steps to reproduce the problem with synthetic data.

## Protecting sensitive information

Use fictional thread titles, messages, account names, file paths, and hostnames in bug reports and test cases. Omit raw conversations, terminal output, credentials, session databases, SSH configuration, and screenshots that reveal personal or project information.

## Using ThreadCue safely

- Run ThreadCue on a trusted Mac. Connect only to SSH hosts you trust and have permission to access.
- Before enabling online summaries, check which account is signed in to the Codex CLI and confirm you have permission to share the selected text. ThreadCue sends excerpts to Codex, and filtering can miss sensitive details.
- Review the [privacy notes in Chinese](PRIVACY.md) for details about local storage, remote access, and the text sent for summaries.

## Preparing a release

Build release archives from an explicit list of files. Keep your development directory out of the archive. Before publishing, verify the archive contents, app signature, commit identity, and licenses. Distribute only code and assets you have the right to share.
