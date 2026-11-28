## research-intern
Agent orchestration workflow for running experiments on HPCs using a user-managed knowledge base.

## Session

Claude runs on **O2** in one tmux session, `ri`, inside a long CPU job, `ri-agent-host`.

**On O2 (once).**

```bash
cd /n/data1/hms/dbmi/zitnik/lab/users/edk005/research-intern
git pull && sbatch bin/agent-host.sbatch
```

The host writes its node name to `~/.ri-agent-host` and restarts the session
every 5 minutes if it is gone. Before its 30-day limit it queues its successor;
Claude resumes with `claude --continue`. A second copy refuses to start. Its log
is `ri-agent-host-<jobid>.out`.

**On Windows (once).** Add to `C:\Users\eddyk\.ssh\config`, next to `o2`:

```
Host o2-ri
    User edk005
    ProxyCommand ssh o2 xargs -a .ri-agent-host -I{} nc {} 22
    StrictHostKeyChecking no
    UserKnownHostsFile NUL
```

**Work session.** Open the folder in VS Code and approve the Duo push:

```powershell
code --folder-uri "vscode-remote://ssh-remote+o2-ri/n/data1/hms/dbmi/zitnik/lab/users/edk005/research-intern"
```

In a terminal, run `bin/attach`. `Ctrl-b [` scrolls, `q` stops scrolling. To
leave, close the terminal tab; never type `/exit`, which stops Claude.

**Restart the host** (after changing its script), on O2 in the repo:
`git pull; old=$(squeue -h -u $USER -n ri-agent-host -o %i); sbatch --dependency=afterany:$old bin/agent-host.sbatch && scancel $old`
