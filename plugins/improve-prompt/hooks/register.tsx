import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

const isArmed = atom({ plugin: 'improve-prompt', key: 'isArmed' } as const, false)
const PERSON = ['composer', 'bridge', 'sdk']

const NAME = 'improve-prompt'

const INTERVIEW = `PROMPT REFINEMENT MODE (requested by the user with the Improve Prompt button).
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
4. Ask the user to approve or edit. Begin the work only after they approve.`

export const register: Register = on => {
  let pending = 0

  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'improve',
      description: 'Refine a prompt: Claude asks questions until the goal, measurements and steps are clear',
    })
    return next(e)
  })

  on('command.run', { command: 'improve' }, async ($, e) => {
    const text = e.args.trim()
    if (!text) {
      return { text: 'Usage: /improve <your prompt>', isTextDisplayOnly: true }
    }
    return { text: `Refining: ${text}`, context: [`${INTERVIEW}\n\nThe user's draft prompt:\n${text}`] }
  })

  on('prompt.submit', async ($, e, next) => {
    if (pending > 0 && e.origin.kind === 'plugin' && e.origin.name === NAME) {
      pending -= 1
      return next({ ...e, context: [...(e.context ?? []), INTERVIEW] })
    }
    if (!e.command && !e.isMeta && PERSON.includes(e.origin.kind) && (await read($, isArmed))) {
      await update($, isArmed, () => false)
      return next({ ...e, context: [...(e.context ?? []), INTERVIEW] })
    }
    return next(e)
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    if (e.props.hasSurvey) return next(e)
    const { Box, Button, Text } = $.ui.resolve(e)
    const armed = await read($, isArmed)

    if (armed) {
      return (
        <Box gap="sm">
          <Text color="success">Improve is on: send your prompt and Claude will refine it first</Text>
          <Button key="cancel" label="Cancel" onPress={() => update($, isArmed, () => false)} />
        </Box>
      )
    }

    return (
      <Box gap="sm">
        <Text dimColor>Refine before starting</Text>
        <Button
          key="improve"
          label="Improve prompt"
          onPress={async () => {
            const { text } = await $.prompt.read()
            if (text.trim() && !e.props.isWorking) {
              pending += 1
              await $.prompt.fill({ text: '', mode: 'replace' })
              await $.prompt.submit({ text, asUser: true })
              return
            }
            await update($, isArmed, () => true)
            $.ui.toast('Improve is on: send your prompt and Claude will refine it first')
          }}
        />
      </Box>
    )
  })
}
