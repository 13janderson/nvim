-- Projects offered by the workspace picker. Each entry is a directory that
-- becomes a workspace. `key` (optional) pins it to <C-Space><key>.
-- Per-machine projects go in projects_local.lua, which is gitignored and
-- merged in by path. Its fields win where both define the same project.
return {
  { path = '~/dotfiles', key = '.' },
  { path = '~/vault', key = 'v' },
  { path = '~/projects/*' },
}
