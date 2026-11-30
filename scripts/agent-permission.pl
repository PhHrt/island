#!/usr/bin/perl
# Hook PermissionRequest de Claude Code : quand Claude Code s'apprête à demander une autorisation,
# demande à Island d'autoriser ou de refuser. Ne se déclenche pas pour les outils déjà autorisés.
# Écrit la demande, attend la réponse pendant 20 s, puis répond à Claude Code sur sa sortie standard.
# Sans réponse, si Island n'est pas ouverte ou si la fonction est désactivée, rien n'est affiché :
# Claude Code demande alors dans le terminal, comme sans Island. Ce script ne doit jamais bloquer longtemps.
use strict;
use utf8;
use warnings;
use JSON::PP;
use File::Path qw(make_path);
use Time::HiRes qw(time sleep);

use constant TIMEOUT => 20;   # doit rester égal à PermissionRequest.timeout (Swift)

my $raw = do { local $/; <STDIN> };
my $in  = eval { JSON::PP->new->utf8->decode(defined $raw ? $raw : '') };
exit 0 unless ref $in eq 'HASH';

exit 0 unless island_wants_decisions();

my $ti = ref $in->{tool_input} eq 'HASH' ? $in->{tool_input} : {};
my $target = '';
for my $key (qw(file_path command pattern url description)) {
    if (defined $ti->{$key} && !ref $ti->{$key} && length $ti->{$key}) { $target = $ti->{$key}; last }
}

my $base    = "$ENV{HOME}/Library/Application Support/Island/agent/permissions";
my $req_dir = "$base/requests";
my $res_dir = "$base/responses";
make_path($req_dir, $res_dir);

my $id       = sprintf('%d-%d-%d', int(time), $$, int(rand(1_000_000)));
my $req_file = "$req_dir/$id.json";
my $res_file = "$res_dir/$id.json";

write_json($req_file, {
    id     => $id,
    tool   => defined $in->{tool_name} ? $in->{tool_name} : '',
    target => substr($target, 0, 300),
    cwd    => defined $in->{cwd} ? $in->{cwd} : '',
    at     => int(time),
});
system('/usr/bin/notifyutil', '-p', 'dev.island.agent.permission');

my $deadline = time + TIMEOUT;
while (time < $deadline) {
    if (-e $res_file) {
        my $res = eval { read_json($res_file) };
        unlink $req_file, $res_file;
        my $decision = ref $res eq 'HASH' ? ($res->{decision} // '') : '';
        if ($decision eq 'allow' || $decision eq 'deny') {
            my %d = (behavior => $decision);
            $d{message} = 'Refusé dans Island' if $decision eq 'deny';
            print JSON::PP->new->utf8->canonical->encode({
                hookSpecificOutput => {
                    hookEventName => 'PermissionRequest',
                    decision      => \%d,
                },
            });
        }
        exit 0;
    }
    sleep 0.2;
}
unlink $req_file, $res_file;
exit 0;

# Island tourne-t-elle, et la fonction est-elle activée (réglage « Agents IA ») ?
sub island_wants_decisions {
    return 0 if system('/usr/bin/pgrep -x Island >/dev/null 2>&1') != 0;
    my $value = `/usr/bin/defaults read dev.island.app agentPermissions 2>/dev/null`;
    chomp $value;
    return $value ne '0';   # clé absente : valeur par défaut, activée
}

sub write_json {
    my ($path, $data) = @_;
    my $tmp = "$path.tmp";
    open my $fh, '>', $tmp or return;
    print {$fh} JSON::PP->new->utf8->canonical->encode($data);
    close $fh;
    rename $tmp, $path;
}

sub read_json {
    my ($path) = @_;
    open my $fh, '<', $path or return undef;
    my $text = do { local $/; <$fh> };
    close $fh;
    return JSON::PP->new->utf8->decode($text);
}
