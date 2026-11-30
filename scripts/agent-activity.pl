#!/usr/bin/perl
# Lit le JSON d'un hook Claude Code sur l'entrée standard et garde l'essentiel, une session par fichier, dans
# ~/Library/Application Support/Island/agent/sessions/<session_id>.json (écriture atomique).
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

my $dir  = "$ENV{HOME}/Library/Application Support/Island/agent/sessions";
my $file = "$dir/$sid.json";
make_path($dir);

my $event = defined $in->{hook_event_name} ? $in->{hook_event_name} : '';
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
for my $key (qw(file_path command pattern url description)) {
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

my %out = (
    session => $sid,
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

# Terminal (tty) du processus Claude Code : on remonte les parents jusqu'au premier qui en a un.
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
