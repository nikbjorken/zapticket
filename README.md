![ZapTicket Screenshot](assets/zapticket-heading.jpg)

ZapTicket is a macOS menu bar application designed to streamline the process of creating Jira tickets. It allows you to quickly create tickets using a global hotkey and a concise text input, minimizing interruptions to your workflow.

### Features

* **Global Hotkey**: Open ZapTicket instantly from anywhere on your Mac using a customizable global hotkey, without requiring Accessibility permissions.
* **Quick Ticket Creation**: Create Jira tickets with a simple, intuitive text-based input format.
* **Autocomplete Suggestions**: Get real-time suggestions for Jira project keys and issue types as you type.
* **Secure Credential Storage**: Your Jira email and API token are stored securely in your macOS Keychain.
* **Jira Issue and Project Navigation**: Quickly open Jira issues or project pages directly from the app.
* **Project Usage Memory**: ZapTicket learns your most frequently used projects and prioritizes them in autocomplete suggestions.
* **Dynamic Hotkey Display**: The instructions in the settings automatically update to show your custom hotkey combination.
* **Required Field Handling**: If a Jira project or issue type requires additional fields, ZapTicket will prompt you to fill them in.
* **Version Display**: Easily check the current version and build number of ZapTicket within the settings.

### How to Use

1.  **Open ZapTicket**: Press the global hotkey (default: `Cmd + Shift + Space`) to open the ZapTicket input window.
2.  **Enter Ticket Information**: Type your ticket details in the following format:
    `PROJECTKEY IssueType Summary: Description`
    * **PROJECTKEY**: The key of your Jira project (e.g., `ZAP`).
    * **IssueType**: The type of issue (e.g., `Task`, `Bug`, `Story`).
    * **Summary**: A concise summary of your ticket.
    * **Description (Optional)**: After a colon `:`, you can add a more detailed description.

    **Examples:**
    * `ZAP Bug User login failing`
    * `PROJ Story Implement new user profile page: As a user, I want to update my profile picture.`
3.  **Autocomplete**:
    * As you type your `PROJECTKEY`, ZapTicket will suggest matching project keys. Press `Tab` to accept the suggestion.
    * After entering a `PROJECTKEY` and a space, start typing your `IssueType` for suggestions. Press `Tab` to accept.
4.  **Create Ticket**: Press `Enter` to create the Jira ticket.
    * If successful, a browser window will open directly to your newly created Jira ticket.
    * If Jira requires additional fields for the selected project/issue type, ZapTicket will prompt you to enter them.
5.  **Navigate Jira**:
    * **Open an existing Jira Issue**: Type a Jira issue key (e.g., `ZAP-123`) and press `Enter` to open that issue directly in your browser.
    * **Search Jira**: To search within a project, type `PROJECTKEY ? your search query` (e.g., `ZAP ? login issues`) and press `Enter`. This will perform a JQL search in your browser.
    * **Open Project Page**: If you type only a `PROJECTKEY` and press `Enter` (without any issue type or summary), ZapTicket will open the main page for that Jira project.
6.  **Close ZapTicket**: Press `Escape` to close the ZapTicket window without creating a ticket. The window will also hide if you click away from it.

### Configuration in Settings

To access ZapTicket's settings:

1.  Click the ZapTicket bolt icon in your macOS menu bar.
2.  Select "ZapTicket Settings".

Here you can configure the following:

* **Jira Domain**: Enter the domain of your Jira instance (e.g., `your-company.atlassian.net` or `jira.your-company.com`).
* **Atlassian Account Email**: Your email address associated with your Jira account.
* **Jira API Token**: Your personal API token for Jira. See the section below on how to obtain this.
* **Global Hotkey**:
    * The current hotkey combination is displayed.
    * Click "Change" to start recording a new hotkey. Press your desired key combination, and it will be set automatically. Click "Stop Recording" to cancel.
* **Clear Autocomplete Memory**: Click this button to clear the stored history of your most used projects. This will reset the project autocomplete suggestions.

#### Jira Email and API Token

ZapTicket uses your Jira email and an API token to authenticate with Jira and create tickets on your behalf. This is a secure method recommended by Atlassian for third-party applications.

* **Jira Email**: This is simply the email address you use to log into your Atlassian (Jira) account.
* **Jira API Token**: An API token acts like a password but is specifically generated for API access. It's more secure than using your actual password directly in applications.

**How to get your Jira API Token:**

1.  Go to [Atlassian's API token page](https://id.atlassian.com/manage/api-tokens) (you will need to be logged into your Atlassian account).
2.  Click **Create API token**.
3.  Give your token a descriptive **Label** (e.g., "ZapTicket").
4.  Click **Create**.
5.  **Important**: Copy the generated API token immediately. You will not be able to see it again once you close the dialog. If you lose it, you'll need to generate a new one.
6.  Paste this token into the "Jira API Token" field in ZapTicket's settings.
