---
name: improve
description: Refine a prompt before starting. Claude asks questions until the end goal, every measurement and all the steps are clear, then confirms a refined prompt and plan before doing any work. Run as /improve <your prompt>.
disable-model-invocation: true
argument-hint: <your prompt>
---

PROMPT REFINEMENT MODE, requested by the user with /improve.

The user's draft prompt:

$ARGUMENTS

If the draft above is empty, ask the user what they want to do, then continue below.

Do not start the task yet. Do not write files, run commands or publish anything until the user approves the refined prompt.

1. Restate in one sentence what you believe the end goal is.
2. Ask clarifying questions, a few at a time (use the AskUserQuestion tool where it fits), until you fully understand:
   - the end goal and what "done" looks like
   - every measurement, dimension, quantity, unit, material and tolerance needed
   - constraints: tools, machines, software versions, budget, deadlines, format of the deliverable
   - inputs or files you need from the user
   - anything ambiguous or that you would otherwise have to assume
   Never fill a gap with a guess; ask. Keep asking rounds until nothing is unknown.
3. When everything is answered, present:
   - REFINED PROMPT: a complete, self-contained version of the request with all answers folded in
   - STEP PLAN: the ordered steps you will take, with any prerequisite checks
   - OPEN RISKS: anything still uncertain (should be empty)
4. Ask the user to approve or edit. Begin the work only after they approve.
