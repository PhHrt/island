#!/usr/bin/perl
# Ligne d'état de Claude Code (réglage `statusLine`) : relaie le quota d'abonnement (`rate_limits` : fenêtres
# de 5 heures et de 7 jours) à Phare, puis affiche une ligne courte dans Claude Code.
# Claude Code n'envoie `rate_limits` qu'aux abonnés Pro / Max, après la première réponse de la session.
# Ce script doit rester rapide : il est relancé après chaque message.
use strict;
use utf8;
use warnings;
use JSON::PP;
use File::Path qw(make_path);

binmode STDOUT, ':encoding(UTF-8)';

my $raw = do { local $/; <STDIN> };
my $in  = eval { JSON::PP->new->utf8->decode(defined $raw ? $raw : '') };
$in = {} unless ref $in eq 'HASH';

my $limits = ref $in->{rate_limits} eq 'HASH' ? $in->{rate_limits} : undef;
if ($limits && (ref $limits->{five_hour} eq 'HASH' || ref $limits->{seven_day} eq 'HASH')) {
    my $dir = "$ENV{HOME}/Library/Application Support/Phare/agent";
    make_path($dir);
    my %keep;
    for my $k (qw(five_hour seven_day)) {
        next unless ref $limits->{$k} eq 'HASH';
        $keep{$k} = { used_percentage => $limits->{$k}{used_percentage}, resets_at => $limits->{$k}{resets_at} };
    }
    my $file = "$dir/usage.json";
    if (open my $fh, '>', "$file.tmp") {
        print {$fh} JSON::PP->new->utf8->canonical->encode({ at => time, rate_limits => \%keep });
        close $fh;
        rename "$file.tmp", $file;
        system('/usr/bin/notifyutil', '-p', 'io.github.phhrt.phare.agent.usage');
    }
}

# Ligne affichée dans Claude Code : modèle, dossier, quota.
my @parts;
my $model = ref $in->{model} eq 'HASH' ? $in->{model}{display_name} : undef;
push @parts, $model if defined $model && length $model;
my $cwd = ref $in->{workspace} eq 'HASH' ? $in->{workspace}{current_dir} : $in->{cwd};
if (defined $cwd && length $cwd) { (my $base = $cwd) =~ s{.*/}{}; push @parts, $base }
if ($limits) {
    my %label = (five_hour => '5 h', seven_day => '7 j');
    for my $k (qw(five_hour seven_day)) {
        next unless ref $limits->{$k} eq 'HASH' && defined $limits->{$k}{used_percentage};
        push @parts, sprintf('%s %d %%', $label{$k}, $limits->{$k}{used_percentage} + 0.5);
    }
}
print @parts ? join(' · ', @parts) : 'Claude Code';
print "\n";
