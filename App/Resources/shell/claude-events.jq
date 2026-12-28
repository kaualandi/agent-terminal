# Conta ao app o que o Claude está fazendo, no formato do plugin claude-code-warp, que o app já lê.
# Sai por `terminalSequence`: os hooks não têm /dev/tty, e o próprio Claude Code escreve a sequência sem embaralhar a tela.
# O início não passa por aqui: ver `_at_claude` em integration.zsh.
def cut($n): if length > $n then .[:$n - 3] + "..." else . end;

.hook_event_name as $name
| if $name == "UserPromptSubmit" then {event: "prompt_submit"}
  elif $name == "PostToolUse" then {event: "tool_complete"}
  elif $name == "PermissionRequest" then
    (.tool_input.command // .tool_input.file_path // (.tool_input | tostring | .[:80]) | cut(120)) as $detail
    | {event: "permission_request", tool_name, summary: ("Wants to run \(.tool_name)" + (if $detail == "" then "" else ": " + $detail end))}
  elif $name == "Notification" then {event: .notification_type, summary: (.message // "Input needed" | cut(120))}
  elif $name == "Stop" then
    {event: "stop", response: (.last_assistant_message // "" | cut(200)),
     background_task_count: (.background_tasks // [] | length), session_cron_count: (.session_crons // [] | length)}
  elif $name == "StopFailure" then {event: "stop_failure", response: .last_assistant_message, error_type: .error}
  elif $name == "Interrupt" then {event: "interrupted"}
  else empty end
| {terminalSequence: "\u001b]777;notify;warp://cli-agent;\({agent: "claude"} + . | tojson)\u0007"}
