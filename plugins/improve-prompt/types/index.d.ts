declare module 'claude-code' {
  interface PluginState {
    'improve-prompt': { isArmed: boolean }
  }
}

export type ImproveState = { isArmed: boolean }
