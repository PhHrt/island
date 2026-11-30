#!/usr/bin/perl
# Lit le JSON d'un hook Claude Code sur l'entrée standard et garde l'essentiel dans
# ~/Library/Application Support/Island/agent/last-activity.json (écriture atomique).
# Le contenu des fichiers (Write, Edit) n'est jamais gardé : seul le chemin, la commande ou le motif l'est.
# Appelé par scripts/agent-hook.sh activity ; ne doit jamais faire échouer le hook, d'où les `exit 0`.
use strict;
use warnings;
use JSON::PP;
use File::Path qw(make_path);

my $raw = do { local $/; <STDIN> };
my $in  = eval { JSON::PP->new->utf8->decode(defined $raw ? $raw : '') };
exit 0 unless ref $in eq 'HASH';

my $ti = ref $in->{tool_input} eq 'HASH' ? $in->{tool_input} : {};
my $target = '';
for my $key (qw(file_path command pattern url description)) {
    if (defined $ti->{$key} && !ref $ti->{$key} && length $ti->{$key}) {
        $target = $ti->{$key};
        last;
    }
}

my %out = (
    event   => defined $in->{hook_event_name} ? $in->{hook_event_name} : '',
    tool    => defined $in->{tool_name} ? $in->{tool_name} : '',
    target  => substr($target, 0, 300),
    cwd     => defined $in->{cwd} ? $in->{cwd} : '',
    message => defined $in->{message} ? substr($in->{message}, 0, 300) : '',
    at      => time,
);

my $dir  = "$ENV{HOME}/Library/Application Support/Island/agent";
my $file = "$dir/last-activity.json";
my $tmp  = "$file.tmp";
make_path($dir);
open my $fh, '>', $tmp or exit 0;
print {$fh} JSON::PP->new->utf8->canonical->encode(\%out);
close $fh;
rename $tmp, $file;
exit 0;
