# Instruções para agentes

## Gerar o DMG

`script/dmg` roda o `script/check`, faz o archive, assina com o Developer ID da Noclaf (time `G52S3NF77R`), notariza e gera `build/Epicteto-<versão>.dmg`. A versão vem de `MARKETING_VERSION` no `project.yml`.

- **Conta:** a da Noclaf precisa estar logada no Xcode (Settings > Accounts), com acesso aos certificados Developer ID gerenciados na nuvem. Não há certificado nem senha de app na máquina: o Xcode assina e notariza por essa conta.
- **Finder:** quem roda o script precisa de uma sessão com tela e de permissão para controlar o Finder, que posiciona os ícones por AppleScript. Ejete qualquer volume `/Volumes/Epicteto` antes.
- **Janela:** as medidas vêm de "Instalação / Medidas" em `design/epicteto.pen`. Se o frame "Instalação / Fundo" mudar, exporte em 1x e 2x e junte num TIFF com as duas representações em 700 pt, em `design/dmg-fundo.tiff`. O `tiffutil -cathidpicheck` grava as duas em 72 dpi, e aí a de 2x vira 1400 pt.
- **Conferir:** `spctl -a -vv -t exec` no app de dentro do DMG deve responder `source=Notarized Developer ID`.
- **Hardened runtime:** é exigido pela notarização. As entitlements, em `App/Epicteto.entitlements`, são as de release do Ghostty, porque os programas que rodam no terminal herdam as permissões do app.

## Publicar

O release sai do `main` depois do merge, nunca de um branch: `script/dmg` e depois `gh release create v<versão> build/Epicteto-<versão>.dmg`.
