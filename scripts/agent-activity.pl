#!/usr/bin/perl
# Lit le JSON d'un hook (Claude Code, Codex ou Gemini CLI, d'après PHARE_AGENT) sur l'entrée standard et garde l'essentiel, une session par fichier, dans
# ~/Library/Application Support/Phare/agent/sessions/<session_id>.json (écriture atomique).
# Le contenu des fichiers (Write, Edit) n'est jamais gardé : seul le chemin, la commande ou le motif l'est.
# Garde aussi de quoi revenir à la session : session de l'app Claude, ou app hôte et terminal (tty).
# SessionEnd supprime le fichier. Appelé par scripts/agent-hook.sh activity ; ne doit jamais faire échouer
# le hook, d'où les `exit 0`.
use strict;
use warnings;
use JSON::PP;
use File::Path qw(make_path);

my $raw = do { local $/; <STDIN> };
my $in  = eval { JSON::PP->new->utf8->decode(defined $raw ? $raw : '') };
exit 0 unless ref $in eq 'HASH';

my $sid = defined $in->{session_id} ? $in->{session_id} : '';
$sid = 'inconnue' unless $sid =~ /^[A-Za-z0-9_-]{1,80}$/;

my $dir  = "$ENV{HOME}/Library/Application Support/Phare/agent/sessions";
my $file = "$dir/$sid.json";
make_path($dir);

my $agent = defined $ENV{PHARE_AGENT} && $ENV{PHARE_AGENT} =~ /^(codex|gemini)$/ ? $ENV{PHARE_AGENT} : 'claude';
my $event = defined $in->{hook_event_name} ? $in->{hook_event_name} : '';
# Gemini a repris la main (ou s'arrête) : son alerte « attend ton accord » n'a plus lieu d'être.
clear_notices($sid) if $agent eq 'gemini' && $event ne 'Notification';
if ($event eq 'SessionEnd') {
    unlink $file;
    exit 0;
}

# Ce qu'on savait déjà de cette session (tty, début), pour ne pas le recalculer à chaque outil.
my $old = {};
if (-e $file && open my $rf, '<', $file) {
    my $text = do { local $/; <$rf> };
    close $rf;
    $old = eval { JSON::PP->new->utf8->decode($text) } || {};
}

my $ti = ref $in->{tool_input} eq 'HASH' ? $in->{tool_input} : {};
my $target = '';
for my $key (qw(file_path absolute_path command pattern url query dir_path description)) {
    if (defined $ti->{$key} && !ref $ti->{$key} && length $ti->{$key}) {
        $target = $ti->{$key};
        last;
    }
}

my $host = defined $ENV{CLAUDE_CODE_HOST_SESSION_ID} ? $ENV{CLAUDE_CODE_HOST_SESSION_ID} : '';
$host = '' unless $host =~ /^local_[A-Za-z0-9-]{1,80}$/;
my $app = defined $ENV{__CFBundleIdentifier} ? $ENV{__CFBundleIdentifier} : '';
$app = '' unless $app =~ /^[A-Za-z0-9.-]{1,120}$/;
my $term = defined $ENV{TERM_PROGRAM} ? $ENV{TERM_PROGRAM} : '';
$term = '' unless $term =~ /^[A-Za-z0-9._-]{1,60}$/;

my $tty = defined $old->{tty} ? $old->{tty} : '';
$tty = find_tty() if $tty eq '' && $host eq '';

# Codex peut passer la commande en liste (« ["git", "status"] ») : on la remet en une ligne.
$target = join(' ', grep { defined && !ref } @{ $ti->{command} }) if $target eq '' && ref $ti->{command} eq 'ARRAY';
# Patch de Codex : l'en-tête suffit pour retrouver le fichier.
$target = $ti->{input} if $target eq '' && defined $ti->{input} && !ref $ti->{input};

my %out = (
    session => $sid,
    agent   => $agent,
    event   => $event,
    tool    => defined $in->{tool_name} ? $in->{tool_name} : '',
    target  => substr($target, 0, 300),
    cwd     => defined $in->{cwd} ? $in->{cwd} : '',
    message => defined $in->{message} ? substr($in->{message}, 0, 300) : '',
    at      => time,
    started => defined $old->{started} ? $old->{started} : time,
    host    => $host,
    app     => $app,
    term    => $term,
    tty     => $tty,
);

my $tmp = "$file.tmp";
open my $fh, '>', $tmp or exit 0;
print {$fh} JSON::PP->new->utf8->canonical->encode(\%out);
close $fh;
rename $tmp, $file;
exit 0;

# Retire les alertes de Gemini pour cette session et prévient l'île.
sub clear_notices {
    my ($session) = @_;
    my $req_dir = "$ENV{HOME}/Library/Application Support/Phare/agent/permissions/requests";
    opendir my $dh, $req_dir or return;
    my $removed = 0;
    for my $name (grep { /\.json$/ } readdir $dh) {
        my $path = "$req_dir/$name";
        open my $fh, '<', $path or next;
        my $text = do { local $/; <$fh> };
        close $fh;
        my $req = eval { JSON::PP->new->utf8->decode($text) } or next;
        next unless ref $req eq 'HASH' && $req->{notice} && defined $req->{session} && $req->{session} eq $session;
        $removed += unlink $path;
    }
    closedir $dh;
    system('/usr/bin/notifyutil', '-p', 'io.github.phhrt.phare.agent.permission') if $removed;
}

# Terminal (tty) du processus de l'agent : on remonte les parents jusqu'au premier qui en a un.
sub find_tty {
    my $pid = getppid();
    for (1 .. 6) {
        last if $pid <= 1;
        my $line = `/bin/ps -o ppid=,tty= -p $pid 2>/dev/null`;
        my ($ppid, $t) = $line =~ /^\s*(\d+)\s+(\S+)/ or last;
        return "/dev/$t" if $t =~ /^ttys\d+$/;
        $pid = $ppid;
    }
    return '';
}
