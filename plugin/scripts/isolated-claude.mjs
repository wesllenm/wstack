// Sessão do Claude Code sem interação, isolada no sistema de arquivos, para avaliação (ablação e regressão do wstack).
// Namespace de montagem em que só a pasta da tentativa fica visível: as pastas de `mask` (o repositório com as respostas
// esperadas, a pasta de trabalho com as outras tentativas, /tmp, transcrições e plugins do usuário) são cobertas por
// tmpfs, e a pasta da tentativa volta por cima. Precisa de root e do unshare; sem eles, roda sem isolamento e devolve
// isolated: false, para o relatório marcar a tentativa.
// Uso: const r = await runIsolated({ dir, cwd, mask, claude, args, env, timeoutMin }); r = { rc, seconds, isolated, stdout }
// A saída fica em <dir>/stream.jsonl e o stderr em <dir>/stderr.
import { openSync, closeSync, readFileSync, rmSync } from 'node:fs';
import { spawn, spawnSync } from 'node:child_process';
import { join, basename } from 'node:path';
import { homedir } from 'node:os';

export const userMask = () => ['projects', 'plugins', 'skills', 'sessions', 'shell-snapshots', 'tasks', 'uploads', 'backups'].map((x) => join(homedir(), '.claude', x));

export function canIsolate() {
  return process.env.ABLATION_ISOLATE !== '0' && process.getuid?.() === 0 && spawnSync('unshare', ['--version']).status === 0;
}

export function runIsolated({ dir, cwd, mask, claude, args, env, timeoutMin }) {
  const isolate = canIsolate();
  const id = basename(dir);
  const inner = `set -e; d=$1; keep=/mnt/abl-$2; wd=$3; n=$4; shift 4; mkdir -p "$keep"; mount --rbind "$d" "$keep"; for m in "\${@:1:n}"; do [ -d "$m" ] && mount -t tmpfs none "$m"; done; shift "$n"; mkdir -p "$d"; mount --move "$keep" "$d"; cd "$wd"; exec "$@"`;
  const cmd = isolate ? ['unshare', ['-m', '--propagation', 'private', 'bash', '-c', inner, '_', dir, id, cwd, String(mask.length), ...mask, claude, ...args]] : [claude, args];
  const start = Date.now();
  // saída direto em arquivo, sem pipe: com o pipe, um passo síncrono do chamador (setup ou checagem de outra tentativa)
  // parava a leitura, e o Claude Code descarta o fim da saída (a linha de resultado) depois de 30 s sem leitor
  const outFile = join(dir, 'stream.jsonl');
  const fo = openSync(outFile, 'w'), fe = openSync(join(dir, 'stderr'), 'a');
  return new Promise((done) => {
    const p = spawn(cmd[0], cmd[1], { cwd, env, stdio: ['ignore', fo, fe] });
    const timer = setTimeout(() => p.kill('SIGTERM'), timeoutMin * 60000);
    p.on('close', (rc) => {
      clearTimeout(timer);
      closeSync(fo); closeSync(fe);
      rmSync(`/mnt/abl-${id}`, { recursive: true, force: true });
      done({ rc, seconds: Math.round((Date.now() - start) / 1000), isolated: isolate, stdout: readFileSync(outFile) });
    });
  });
}
