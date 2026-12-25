#!/usr/bin/env python3
"""Integration tests using temporary repositories, not an external Git host."""
import os
import pty
import select
import signal
import time
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
COMMANDS = ['gb', 'gbc', 'gbd', 'gbh', 'gbl', 'gbp', 'gbr', 'gbs', 'gbt', 'gbtt', 'gp']

FZF = r'''#!/usr/bin/env python3
import os
from pathlib import Path
import sys

args = sys.argv[1:]
env = os.environ
if env.get('MOCK_REQUIRE_TTY'):
    with open('/dev/tty', 'r') as tty:
        if os.tcgetpgrp(tty.fileno()) != os.getpgrp():
            sys.exit('fzf is in a background process group')
        print('GBTT-PICKER-READY', file=sys.stderr, flush=True)
        if not tty.readline():
            sys.exit(130)
if '--read0' in args:
    rows = sys.stdin.buffer.read().split(b'\0')
    rows = [r for r in rows if r]
    Path(env['MOCK_CAPTURE']).write_bytes(b'\0'.join(rows))
    match = env.get('MOCK_PROJECT', '').encode()
    chosen = next((r for r in rows if match in r), None)
    if chosen is not None:
        sys.stdout.buffer.write(chosen + b'\0')
        sys.exit(0)
    sys.exit(1)

rows = sys.stdin.read().splitlines()
if '--expect=enter,ctrl-e,alt-h' in args:
    Path(env['MOCK_CAPTURE']).write_text('\n'.join(rows))
    selected = env.get('MOCK_COMMAND', 'gp')
    for row in rows:
        if row.split('\t')[0] == selected:
            sys.stdout.write(env.get('MOCK_KEY', 'enter') + '\n' + row + '\n')
            sys.exit(0)
elif 'MOCK_HOOK_QUEUE' in env and any(a.startswith(('--prompt=Commit hook', '--prompt=Хук коммита')) for a in args):
    queue = Path(env['MOCK_HOOK_QUEUE'])
    choices = queue.read_text().splitlines()
    header = next(a for a in args if a.startswith('--header='))
    Path(env['MOCK_CAPTURE']).write_text('\n'.join(rows) + '\n' + header)
    if choices:
        queue.write_text('\n'.join(choices[1:]))
        for row in rows:
            if row.split('\t')[1].startswith(choices[0] + ' '):
                print(row)
                sys.exit(0)
    sys.exit(130)
elif env.get('GBT_CACHE_DIR') and any(a.startswith('--preview=cat') for a in args):
    Path(env['MOCK_CAPTURE']).write_text('\n'.join(rows))
    for row in rows:
        if row.split('\t')[2].split()[0] == env.get('MOCK_TASK', 'task-1'):
            identifier = row.split('\t')[0]
            preview = Path(env['GBT_CACHE_DIR']) / ('preview-' + identifier)
            Path(env['MOCK_PREVIEW']).write_text(preview.read_text())
            print(row)
            sys.exit(0)
elif rows:
    target = env.get('MOCK_STATUS', env.get('MOCK_PROJECT', ''))
    print(next((row for row in rows if target in row), rows[0]))
    sys.exit(0)
sys.exit(1)
'''


class Integration(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.home = self.base / 'home'
        self.home.mkdir()
        self.projects = self.home / 'all projects'
        self.projects.mkdir()
        self.config = self.home / '.config' / 'gbtt' / 'config'
        self.config.parent.mkdir(parents=True)
        self.config.write_text('GBTT_PROJECTS_DIR="$HOME/all projects"\n')
        self.mock = self.base / 'mock'
        self.mock.mkdir()
        fake = self.mock / 'fzf'
        fake.write_text(FZF)
        fake.chmod(0o755)
        self.capture = self.base / 'capture'
        self.preview = self.base / 'preview'
        self.env = os.environ.copy()
        for key in list(self.env):
            if key.startswith(('GIT_', 'GBTT_', 'XDG_')):
                del self.env[key]
        self.env.update({
            'HOME': str(self.home),
            'PATH': f'{self.mock}:{ROOT / "bin"}:{os.environ["PATH"]}',
            'LANG': 'C.UTF-8',
            'LC_ALL': 'C.UTF-8',
            'GIT_CONFIG_NOSYSTEM': '1',
            'GIT_AUTHOR_NAME': 'Test User',
            'GIT_AUTHOR_EMAIL': 'test@example.invalid',
            'GIT_COMMITTER_NAME': 'Test User',
            'GIT_COMMITTER_EMAIL': 'test@example.invalid',
            'GIT_EDITOR': 'false',
            'MOCK_CAPTURE': str(self.capture),
            'MOCK_PREVIEW': str(self.preview),
        })

    def run_cmd(self, args, cwd=None, expected=0, data=None, env=None, binary=False):
        result = subprocess.run(
            [str(x) for x in args], cwd=cwd or self.home,
            env=self.env | (env or {}), input=data, capture_output=True,
            text=not binary, timeout=30
        )
        self.assertEqual(result.returncode, expected, f'{args}: {result.stdout}\n{result.stderr}')
        return result.stdout

    def git(self, repo, *args, **kwargs):
        return self.run_cmd(['git', '-C', repo, *args], **kwargs).strip()

    def repo(self, name, branch='task-1', description=None, status=None):
        repo = self.projects / name
        repo.mkdir()
        self.git(repo, 'init', '-b', 'main')
        self.git(repo, 'commit', '--allow-empty', '-m', 'initial')
        if branch:
            self.git(repo, 'switch', '-c', branch)
            if description:
                self.git(repo, 'config', f'branch.{branch}.description', description)
            if status:
                self.git(repo, 'config', f'branch.{branch}.taskstatus', status)
        return repo

    def test_help_and_language_settings(self):
        for cmd in COMMANDS:
            expected = (ROOT / 'help' / 'en' / f'{cmd}.txt').read_text()
            self.assertEqual(self.run_cmd([cmd, '--help']), expected)
        self.config.write_text(self.config.read_text() + 'GBTT_LANG=ru\n')
        for cmd in COMMANDS:
            expected = (ROOT / 'help' / 'ru' / f'{cmd}.txt').read_text()
            self.assertEqual(self.run_cmd([cmd, '--help']), expected)
        self.assertEqual(self.run_cmd(['gbtt', '--help', 'gbr']),
                         (ROOT / 'help/ru/gbr.txt').read_text())
        self.assertEqual(self.run_cmd(['gbc', '--help'], env={'GBTT_LANG': 'en'}),
                         (ROOT / 'help/en/gbc.txt').read_text())
        self.run_cmd(['gbtt', '--help'], expected=2, env={'GBTT_LANG': 'invalid'})
        self.run_cmd(['gp'], expected=1,
                     env={'GBTT_PROJECTS_DIR': str(self.base / 'missing')})

    def test_installer_links_and_conflicts(self):
        bin_dir = self.home / '.local/bin'
        bin_dir.mkdir(parents=True)
        foreign = bin_dir / 'gbc'
        foreign.write_text('keep me')
        self.run_cmd([ROOT / 'install.sh'], expected=1)
        self.assertEqual(foreign.read_text(), 'keep me')
        self.assertFalse((bin_dir / 'gb').exists())
        foreign.unlink()
        for _ in range(2):
            self.run_cmd([ROOT / 'install.sh'])
        for cmd in COMMANDS:
            self.assertTrue((bin_dir / cmd).is_symlink())
            self.assertEqual((bin_dir / cmd).resolve(), ROOT / 'bin' / cmd)
        self.assertEqual(self.run_cmd([bin_dir / 'gbc', '--help']),
                         (ROOT / 'help/en/gbc.txt').read_text())
        for cmd in ('gp', 'gbt', 'gbtt'):
            self.assertTrue((self.home / f'.config/fish/functions/{cmd}.fish').is_symlink())
        foreign = bin_dir / 'gbc'
        foreign.unlink()
        foreign.write_text('keep me')
        self.run_cmd([ROOT / 'install.sh', '--uninstall'])
        self.assertEqual(foreign.read_text(), 'keep me')
        self.assertFalse((bin_dir / 'gb').exists())
        self.assertTrue(self.config.exists())

    def test_status_descriptions_and_task_picker(self):
        a = self.repo('a', description='Task title', status='testing')
        b = self.repo('long project name')
        self.repo('other', branch='task-2')
        self.git(a, 'branch', 'dev')
        self.git(a, 'branch', 'tst')
        self.git(a, 'branch', 'master')
        self.assertIn('Task title', self.run_cmd(['gbd'], cwd=b))
        self.assertEqual(self.git(b, 'config', 'branch.task-1.description'), 'Task title')
        self.assertTrue(self.run_cmd(['gbp', 'task-1']).startswith('Task title\n\n'))
        self.assertIn('* [TEST] task-1', self.run_cmd(['gbl'], cwd=b))
        self.assertEqual(self.run_cmd(['gbt', '--select-task', '--status', 'testing']), 'task-1\n')
        self.assertIn('a\n', self.preview.read_text())
        self.assertIn('long project name  <not set>', self.preview.read_text())
        for excluded in ('main', 'master', 'tst', 'dev', 'task-2'):
            self.assertNotRegex(self.capture.read_text(), rf'\b{excluded}\b')
        self.run_cmd(['gbs', 'task-1', 'testing'])
        self.assertEqual(self.git(b, 'config', 'branch.task-1.taskstatus'), 'testing')
        self.run_cmd(['gbt', '--select-task'], env={'GBTT_LANG': 'ru'})
        self.assertEqual(self.preview.read_text(), 'a\nlong project name\n')
        self.git(b, 'config', 'branch.task-1.taskstatus', 'in-progress')
        self.assertIn('task-1: conflict', self.run_cmd(['gbs', '--show', 'task-1']))
        self.run_cmd(['gbt', '--select-task', '--status', 'conflict'])
        lines = self.preview.read_text().splitlines()
        self.assertEqual(lines[0].index('testing'), lines[1].index('in-progress'))
        self.run_cmd(['gbs', 'task-1'], env={'MOCK_STATUS': 'testing'})
        self.assertEqual(self.git(b, 'config', 'branch.task-1.taskstatus'), 'testing')

    def test_create_and_remove_using_local_origin(self):
        self.repo('a', description='Shared title', status='testing')
        repo = self.repo('b', branch=None)
        bare = self.base / 'remote.git'
        self.run_cmd(['git', 'init', '--bare', '-b', 'main', bare])
        self.git(repo, 'remote', 'add', 'origin', str(bare))
        self.git(repo, 'push', '-u', 'origin', 'main')
        other = self.base / 'other'
        self.run_cmd(['git', 'clone', bare, other])
        self.git(other, 'commit', '--allow-empty', '-m', 'new upstream commit')
        self.git(other, 'push', 'origin', 'main')
        self.run_cmd(['gbc', 'task-1'], cwd=repo)
        self.assertEqual(self.git(repo, 'branch', '--show-current'), 'task-1')
        self.assertEqual(self.git(repo, 'config', 'branch.task-1.description'), 'Shared title')
        self.assertEqual(self.git(repo, 'config', 'branch.task-1.taskstatus'), 'testing')
        self.assertEqual(self.git(repo, 'rev-parse', 'HEAD'), self.git(other, 'rev-parse', 'HEAD'))
        self.assertEqual(self.git(bare, 'rev-parse', 'refs/heads/task-1'), self.git(repo, 'rev-parse', 'HEAD'))
        self.run_cmd(['gbc', 'task-1'], cwd=repo, expected=1)
        self.run_cmd(['gbr', 'main'], expected=1)
        self.run_cmd(['gbr', 'task-1'], data='n\n')
        self.git(repo, 'show-ref', '--verify', 'refs/heads/task-1')
        (repo / 'untracked').write_text('keep me')
        self.run_cmd(['gbr', 'task-1'], data='y\n', expected=1)
        self.git(repo, 'show-ref', '--verify', 'refs/heads/task-1')
        (repo / 'untracked').unlink()
        self.run_cmd(['gbr', 'task-1'], data='y\n')
        self.assertEqual(self.git(repo, 'branch', '--show-current'), 'main')
        self.git(repo, 'show-ref', '--quiet', '--verify', 'refs/heads/task-1', expected=1)
        self.git(repo, 'show-ref', '--quiet', '--verify', 'refs/remotes/origin/task-1', expected=1)
        self.git(bare, 'show-ref', '--verify', 'refs/heads/task-1')

    def test_launcher_context_and_dispatch(self):
        repo = self.repo('a')
        expected = (ROOT / 'help/en/gbr.txt').read_text()
        self.assertEqual(self.run_cmd(['gbtt'], env={'MOCK_COMMAND': 'gbr', 'MOCK_KEY': 'alt-h'}), expected)
        outside = [row.split('\t')[0] for row in self.capture.read_text().splitlines()]
        self.assertEqual(set(outside), {'gbh', 'gbp', 'gbr', 'gbs', 'gbt', 'gp'})
        self.assertEqual(self.run_cmd(['gbtt', '--dispatch'], cwd=repo, binary=True,
                                      env={'MOCK_COMMAND': 'gbc', 'MOCK_KEY': 'alt-h'}),
                         b'help\0gbc\0')
        self.assertEqual(len(self.capture.read_text().splitlines()), 10)
        self.assertEqual(self.run_cmd(['gbtt', '--dispatch'], binary=True,
                                      env={'MOCK_COMMAND': 'gp'}), b'run\0gp\0')

    def hook_menu(self, *choices, env=None):
        queue = self.base / 'hook_queue'
        queue.write_text('\n'.join(choices))
        self.run_cmd(['gbh'], env={'MOCK_HOOK_QUEUE': str(queue)} | (env or {}))
        return self.capture.read_text()

    def test_hook_install_and_real_commits(self):
        repo = self.repo('project space')
        hook = repo / '.git/hooks/commit-msg'
        self.assertIn('Not installed', self.hook_menu())
        self.assertIn('Installed (GBTT)', self.hook_menu(repo.name))
        self.assertTrue(hook.is_symlink())
        self.assertEqual(hook.resolve(), ROOT / 'hooks/commit-msg')
        self.git(repo, 'commit', '--allow-empty', '-m', 'some work')
        self.assertEqual(self.git(repo, 'log', '-1', '--format=%s'), 'TASK-1 some work')
        self.git(repo, 'commit', '--allow-empty', '-m', 'task-2 more work')
        self.assertEqual(self.git(repo, 'log', '-1', '--format=%s'), 'TASK-2 more work')
        before = self.git(repo, 'rev-parse', 'HEAD')
        self.git(repo, 'commit', '--allow-empty', '-m', '', expected=1)
        self.assertEqual(self.git(repo, 'rev-parse', 'HEAD'), before)
        self.assertIn('Установлен (GBTT)', self.hook_menu(env={'GBTT_LANG': 'ru'}))
        self.assertIn('Not installed', self.hook_menu(repo.name))
        self.assertFalse(hook.is_symlink())
        self.assertTrue((ROOT / 'hooks/commit-msg').exists())

    def test_hook_backup_and_restore(self):
        repo = self.repo('foreign')
        hook = repo / '.git/hooks/commit-msg'
        backup = hook.with_name('commit-msg.gbtt-backup')
        hook.write_text('#!/bin/sh\nexit 0\n')
        hook.chmod(0o751)
        self.assertIn('Other hook', self.hook_menu())
        self.hook_menu(repo.name)
        self.assertTrue(hook.is_symlink())
        self.assertEqual(backup.read_text(), '#!/bin/sh\nexit 0\n')
        self.assertEqual(backup.stat().st_mode & 0o777, 0o751)
        self.hook_menu(repo.name)
        self.assertFalse(hook.is_symlink())
        self.assertFalse(backup.exists())
        self.assertEqual(hook.stat().st_mode & 0o777, 0o751)
        hook.unlink()
        hook.symlink_to('missing-relative-hook')
        self.hook_menu(repo.name)
        self.assertEqual(os.readlink(backup), 'missing-relative-hook')
        self.hook_menu(repo.name)
        self.assertEqual(os.readlink(hook), 'missing-relative-hook')
        self.assertFalse(backup.is_symlink())
        backup.write_text('existing backup')
        self.assertIn('Backup already exists', self.hook_menu(repo.name))
        self.assertEqual(backup.read_text(), 'existing backup')
        self.assertEqual(os.readlink(hook), 'missing-relative-hook')

    def test_hook_legacy_marker_and_custom_directory(self):
        legacy = self.repo('legacy')
        hook = legacy / '.git/hooks/commit-msg'
        hook.symlink_to(self.projects / 'dotfiles-nix/configs/git/hooks/commit-msg')
        self.assertIn('Installed (legacy)', self.hook_menu())
        self.hook_menu(legacy.name, legacy.name)
        self.assertEqual(hook.resolve(), ROOT / 'hooks/commit-msg')
        self.assertFalse(hook.with_name('commit-msg.gbtt-backup').exists())

        copied = self.repo('copied')
        shutil.copy2(ROOT / 'hooks/commit-msg', copied / '.git/hooks/commit-msg')
        self.hook_menu(copied.name)
        self.assertFalse((copied / '.git/hooks/commit-msg').exists())

        custom = self.repo('custom')
        shared = self.base / 'shared hooks'
        shared.mkdir()
        original = shared / 'commit-msg'
        original.write_text('do not touch')
        self.git(custom, 'config', 'core.hooksPath', str(shared))
        self.assertIn('custom/shared: read-only', self.hook_menu(custom.name))
        self.assertEqual(original.read_text(), 'do not touch')
        self.assertFalse((shared / 'commit-msg.gbtt-backup').exists())

    def test_hook_shared_worktree(self):
        repo = self.repo('primary')
        worktree = self.projects / 'linked'
        self.git(repo, 'worktree', 'add', '-b', 'another-branch', str(worktree))
        listing = self.hook_menu(worktree.name)
        self.assertEqual(listing.count('Installed (GBTT)'), 2)
        self.assertTrue((repo / '.git/hooks/commit-msg').is_symlink())
        self.hook_menu(repo.name)
        self.assertFalse((repo / '.git/hooks/commit-msg').is_symlink())

    def test_gp_shows_only_project_names(self):
        repo = self.repo('project space')
        self.repo('another')
        (self.projects / '.git-hidden').mkdir()
        (repo / 'nested').mkdir()
        env = {'MOCK_PROJECT': repo.name}

        self.assertEqual(self.run_cmd(['gp'], env=env), str(repo) + '\n')
        self.assertEqual(self.capture.read_bytes().split(b'\0'), [b'another', b'project space'])
        self.assertEqual(self.run_cmd(['gp', '--print0'], env=env, binary=True),
                         os.fsencode(repo) + b'\0')
        self.run_cmd(['gp'], expected=1, env={'MOCK_PROJECT': 'missing'})

    def test_zsh_interactive_picker(self):
        if not shutil.which('zsh'):
            self.skipTest('Zsh is not installed')
        repo = self.repo('project space')
        adapter = ROOT / 'shell/zsh/gbtt.zsh'

        for command, selected, expected_pickers in (
            ('gp', 'gp', 1),
            ('gbt', 'gbt', 1),
            ('gbtt', 'gp', 2),
            ('gbtt', 'gbt', 2),
        ):
            with self.subTest(command=command, selected=selected):
                pid, master = pty.fork()
                if pid == 0:
                    os.chdir(self.home)
                    env = self.env | {
                        'MOCK_REQUIRE_TTY': '1',
                        'MOCK_PROJECT': repo.name,
                        'MOCK_COMMAND': selected,
                        'TERM': 'xterm',
                    }
                    os.execvpe('zsh', ['zsh', '-fic',
                        f'source "{adapter}"; {command} && print -r -- "GBTT-DONE:$PWD"'], env)

                output = b''
                answered = 0
                deadline = time.monotonic() + 10
                try:
                    while time.monotonic() < deadline:
                        readable, _, _ = select.select([master], [], [], 0.2)
                        if not readable:
                            continue
                        try:
                            chunk = os.read(master, 4096)
                        except OSError:
                            break
                        if not chunk:
                            break
                        output += chunk
                        while output.count(b'GBTT-PICKER-READY') > answered:
                            os.write(master, b'\n')
                            answered += 1
                    self.assertIn(os.fsencode(f'GBTT-DONE:{repo}'), output)
                    self.assertEqual(answered, expected_pickers)
                finally:
                    os.close(master)
                    try:
                        os.kill(pid, signal.SIGHUP)
                    except ProcessLookupError:
                        pass
                    os.waitpid(pid, 0)

    def test_shell_adapters(self):
        repo = self.repo('project space')
        env = {'MOCK_PROJECT': repo.name}
        for shell, script in [('bash', 'shell/bash/gbtt.bash'), ('zsh', 'shell/zsh/gbtt.zsh'),
                              ('fish', None)]:
            if not shutil.which(shell):
                continue
            with self.subTest(shell=shell):
                if shell == 'fish':
                    sources = '; '.join(f'source "{ROOT}/shell/fish/functions/{c}.fish"' for c in ('gp','gbt','gbtt'))
                else:
                    sources = f'source "{ROOT / script}"'
                for command in ('gp', 'gbt', 'gbtt'):
                    result = self.run_cmd([shell, '-c', f'{sources}; {command}; pwd'], env=env)
                    self.assertEqual(result.strip(), str(repo))
                result = self.run_cmd([shell, '-c', f'{sources}; gbtt; pwd'],
                                      env=env | {'MOCK_COMMAND': 'gbt'})
                self.assertEqual(result.strip(), str(repo))
                self.assertEqual(self.run_cmd([shell, '-c', f'{sources}; gp --help']),
                                 (ROOT / 'help/en/gp.txt').read_text())


if __name__ == '__main__':
    unittest.main(verbosity=2)
