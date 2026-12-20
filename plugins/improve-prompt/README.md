# Improve Prompt

A Claude Code mod that adds an **Improve prompt** button above the prompt box and an `/improve` command.

Type your request, then press Improve prompt instead of Enter (or run `/improve <your prompt>`). Where
the app's prompt box can't be read (the desktop or mobile app, a cloud session), press Improve prompt
first: the band turns on, and the next prompt you send is refined. Claude
does not start the work. It restates the end goal, then asks questions in rounds until it knows what
"done" looks like, every measurement, unit, material and tolerance, the tools and software involved,
and the files it needs. It then shows a refined prompt, a step plan and any open risks, and begins only
after you approve.

## Install

At the prompt of a Claude Code terminal session:

```
/plugin install improve-prompt --marketplace canadianmark/nothing-great
```

Answer `y` to add the marketplace, then pick a scope (user scope loads it in every session).

From a shell:

```
claude plugin install improve-prompt --marketplace canadianmark/nothing-great
```

In the desktop app, where `/plugin` does not run: click + next to the prompt box, then Plugins, Add
marketplace with `canadianmark/nothing-great`, then Add plugin.
