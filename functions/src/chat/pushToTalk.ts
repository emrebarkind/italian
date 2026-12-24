// Push-to-talk chat: shared constants for createChatSession and chatTurn.

/** Gatto ends the chat by finishing its goodbye line with this marker. */
export const END_MARKER = '<end/>'

/**
 * Appended to Gatto's system prompt for push-to-talk sessions: there is no
 * live call to hang up, so Gatto marks its goodbye instead.
 */
export const PUSH_TO_TALK_ADDENDUM = `

## Push to talk
{{user_name}} holds a button to talk, so each of their turns arrives as one finished message. Their words come from speech recognition: if a turn is unclear, ask them to say it again. Only when the <turn_instruction> tells you to wrap up, say goodbye and write ${END_MARKER} after your last word.`
