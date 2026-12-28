# Conta ao app o que o agente (`--arg agent claude` ou `codex`) está fazendo, no formato do plugin claude-code-warp.
# Os hooks não têm /dev/tty. No Claude, a sequência sai por `terminalSequence`, e ele a escreve sem embaralhar a tela.
# O Codex não tem esse campo: o hook a escreve no terminal do painel, e o stdout fica vazio, senão vira contexto do modelo.
# O início não passa por aqui: ver `_at_started` em integration.zsh. A sessão serve para retomar um Claude congelado.
def cut($n): if length > $n then .[:$n - 3] + "..." else . end;

.hook_event_name as $name
| .session_id as $session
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
| "\u001b]777;notify;warp://cli-agent;\({agent: $agent, session_id: $session} + . | tojson)\u0007"
| if $agent == "claude" then {terminalSequence: .} end
