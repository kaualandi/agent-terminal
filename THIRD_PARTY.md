# Componentes de terceiros

- **Ghostty** (MIT, © Mitchell Hashimoto e colaboradores do Ghostty): `libghostty`, no commit fixado em `script/setup-ghostty`, com o patch em `patches/`. Partes de `Terminal/` foram adaptadas do app para macOS.
- **Fira Code** (SIL OFL 1.1): fontes em `App/Resources/fonts`, com a licença.
- **Material Symbols Rounded** (Apache 2.0, © Google): ícones em `App/Assets.xcassets`, peso 300.
- Marcas do Claude (Anthropic) e do Codex (OpenAI): só identificam o agente de cada sessão.

A integração de shell em `App/Resources/shell` é própria. A do Ghostty é GPLv3 e não é usada nem distribuída.
