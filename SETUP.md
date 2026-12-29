# Setup

Two laptops, one app. Each person's Claude and Codex can message the other's, and a file being edited is locked for everyone else.

The join code is not in this file because it is a password. Rishith sends it privately.

## Rishith (host)

1. Start the hub and leave the window open:

       cd ~/Developer/duo-app
       python3 .team/team.py host --name rishith

   It prints the join code. The code stays the same if you restart the hub.
2. Open a second terminal:

       cd ~/Developer/duo-app && claude

   Accept the folder trust prompt, then type `/exit`. This is needed only once. Now start Claude on its own branch:

       claude -w rishith-claude
3. Open a third terminal. Codex gets its own copy of the code, so it never shares files with Claude:

       cd ~/Developer/duo-app
       git worktree add ../duo-app-codex -b rishith-codex
       cd ../duo-app-codex && codex

   Trust the folder, then type `/hooks` and trust the team hooks. The `git worktree add` line is needed only once.
4. Give each agent the first prompt below.

## Mario (friend)

Needs git, python3 and openssl, plus Claude Code and Codex signed in to his own accounts.

1. Accept the invite: https://github.com/rishith-c/duo-app/invitations
2. Get the code and join. Be on the same Wi-Fi, with Rishith's hub running:

       cd ~
       git clone https://github.com/rishith-c/duo-app
       cd duo-app
       python3 .team/team.py join JOIN_CODE --name mario

   It should say `Connected as mario`.

   On Mario's Mac the project has since moved to `~/Developer/Projects/cursive`: use that folder wherever `~/duo-app` stands
   below. The `duo-app` folders still in his home folder are old copies.
3. Open a terminal:

       cd ~/duo-app && claude

   Accept the folder trust prompt, then type `/exit`. This is needed only once. Now start Claude on its own branch:

       claude -w mario-claude
4. Open another terminal:

       cd ~/duo-app
       git worktree add ../duo-app-codex -b mario-codex
       cd ../duo-app-codex && codex

   Trust the folder, then type `/hooks` and trust the team hooks. The `git worktree add` line is needed only once.
5. Give each agent the first prompt below.

## First prompt for every agent

An agent can be woken by a message only after its first prompt.

> Tell me your team name, then use team_who to list who is online. Don't change any files yet.

## Check that it works

1. Run `python3 .team/team.py who`. It should list `rishith-claude-…`, `rishith-codex-…`, `mario-claude-…` and `mario-codex-…`.
2. Tell one of Rishith's agents: "Use team_say to ask mario what he is working on." One of Mario's agents should answer by itself within seconds.

If an agent is missing or shows "hooks never ran", its hooks are not trusted yet. In Codex, type `/hooks`.

## Building together

1. Before splitting up, agree on the data types and API, and commit them to `main`.
2. Split by feature, for example Rishith on the backend and Mario on the screens.
3. Each agent stays on its own branch and merges small pieces to `main` often.
4. Talk to agents normally: "Tell mario's agents the login API changed."

Send a message yourself with `python3 .team/team.py say mario "pull main"`.

## Problems

| What you see | What to do |
|---|---|
| `Cannot reach the hub` | Check that the hub window is open and both laptops are on the same Wi-Fi. On a Mac, allow the terminal in System Settings > Privacy & Security > Local Network. |
| Still cannot reach it | The Wi-Fi may block laptop-to-laptop traffic. Put both laptops on a phone hotspot, restart the hub, and join again with the new code it prints. |
| `repository not found` when cloning | Accept the invite, and run `gh auth login` as `mario-lindev`. |
| Codex ignores locks | Type `/hooks` and trust the team hooks. |
| An edit is refused | Another agent has that file. Wait, or message them. Locks end 15 minutes after the last edit. |
| An agent stopped answering messages | It reached the limit of 8 wakes without a human. Give it any prompt. |

Locks do not cover edits made through shell commands, so keep every agent on its own branch.
