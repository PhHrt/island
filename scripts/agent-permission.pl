#!/usr/bin/perl
# Hook PermissionRequest de Claude Code : quand Claude Code s'apprête à demander une autorisation,
# demande à Phare d'autoriser ou de refuser. Ne se déclenche pas pour les outils déjà autorisés.
# Écrit la demande, attend la réponse pendant 20 s, puis répond à Claude Code sur sa sortie standard.
# Hook PreToolUse sur AskUserQuestion : montre les questions à choix dans Phare et renvoie les réponses
# (60 s ; « Terminal » dans l'île rend la main tout de suite).
# Hook PreToolUse sur ExitPlanMode : montre le plan dans Phare ; « Accepter » le valide, « Continuer à planifier »
# le refuse avec la remarque de l'utilisateur, que Claude reçoit (120 s).
# Codex passe par le même hook PermissionRequest, avec la même réponse.
# Gemini CLI ne laisse pas répondre : son hook Notification (ToolPermission) écrit une simple alerte, sans attendre ;
# l'île propose de revenir au terminal, et l'alerte disparaît dès que Gemini reprend (scripts/agent-activity.pl).
# Sans réponse, si Phare n'est pas ouverte ou si la fonction est désactivée, rien n'est affiché :
# Claude Code demande alors dans le terminal, comme sans Phare. Ce script ne doit jamais bloquer longtemps.
use strict;
use utf8;
use warnings;
use JSON::PP;
use File::Path qw(make_path);
use Time::HiRes qw(time sleep);

use constant TIMEOUT          => 20;   # doit rester égal à PermissionRequest.timeout (Swift)
use constant QUESTION_TIMEOUT => 60;   # doit rester égal à PermissionRequest.questionTimeout (Swift)
use constant PLAN_TIMEOUT     => 120;  # doit rester égal à PermissionRequest.planTimeout (Swift)
use constant NOTICE_TIMEOUT   => 120;  # doit rester égal à PermissionRequest.noticeTimeout (Swift)

my $raw = do { local $/; <STDIN> };
my $in  = eval { JSON::PP->new->utf8->decode(defined $raw ? $raw : '') };
exit 0 unless ref $in eq 'HASH';

exit 0 unless island_wants_decisions();

my $agent = defined $ENV{PHARE_AGENT} && $ENV{PHARE_AGENT} =~ /^(codex|gemini)$/ ? $ENV{PHARE_AGENT} : 'claude';
my $session = defined $in->{session_id} && $in->{session_id} =~ /^[A-Za-z0-9_-]{1,80}$/ ? $in->{session_id} : '';
my $ti = ref $in->{tool_input} eq 'HASH' ? $in->{tool_input} : {};
my $event = defined $in->{hook_event_name} ? $in->{hook_event_name} : 'PermissionRequest';

my $base    = "$ENV{HOME}/Library/Application Support/Phare/agent/permissions";
my $req_dir = "$base/requests";
my $res_dir = "$base/responses";

if ($event eq 'Notification') {
    # Alerte de Gemini : seulement pour une demande d'autorisation.
    exit 0 unless $agent eq 'gemini' && ($in->{notification_type} // '') eq 'ToolPermission';
    my $d = ref $in->{details} eq 'HASH' ? $in->{details} : {};
    my ($tool, $what) = ('', '');
    if (($d->{type} // '') eq 'exec' && defined $d->{command} && !ref $d->{command}) {
        ($tool, $what) = ('run_shell_command', $d->{command});
    } elsif (($d->{type} // '') eq 'edit') {
        $tool = 'replace';
        $what = defined $d->{filePath} && !ref $d->{filePath} ? $d->{filePath} : ($d->{fileName} // '');
    } else {
        $what = defined $d->{title} && !ref $d->{title} ? $d->{title} : ($in->{message} // '');
    }
    make_path($req_dir);
    my $id = sprintf('%d-%d-%d', int(time), $$, int(rand(1_000_000)));
    write_json("$req_dir/$id.json", {
        id      => $id,
        agent   => $agent,
        session => $session,
        notice  => JSON::PP::true,
        tool    => $tool,
        target  => substr($what, 0, 300),
        cwd     => defined $in->{cwd} ? $in->{cwd} : '',
        at      => int(time),
        timeout => NOTICE_TIMEOUT,
    });
    system('/usr/bin/notifyutil', '-p', 'io.github.phhrt.phare.agent.permission');
    exit 0;
}
my $tool  = defined $in->{tool_name} ? $in->{tool_name} : '';
my $is_question = $event eq 'PreToolUse' && $tool eq 'AskUserQuestion';
my $is_plan     = $event eq 'PreToolUse' && $tool eq 'ExitPlanMode';
# PreToolUse ne sert qu'aux questions et aux plans : tout autre outil suit le circuit normal.
exit 0 if $event eq 'PreToolUse' && !$is_question && !$is_plan;
my $plan = $is_plan && defined $ti->{plan} && !ref $ti->{plan} ? $ti->{plan} : undef;
exit 0 if $is_plan && !(defined $plan && length $plan);
my $questions = $is_question && ref $ti->{questions} eq 'ARRAY' ? $ti->{questions} : undef;
exit 0 if $is_question && !($questions && @$questions);
my $timeout = $is_plan ? PLAN_TIMEOUT : $is_question ? QUESTION_TIMEOUT : TIMEOUT;
my $target = '';
for my $key (qw(file_path command pattern url description)) {
    if (defined $ti->{$key} && !ref $ti->{$key} && length $ti->{$key}) { $target = $ti->{$key}; last }
}
$target = join(' ', grep { defined && !ref } @{ $ti->{command} }) if $target eq '' && ref $ti->{command} eq 'ARRAY';
$target = $ti->{input} if $target eq '' && defined $ti->{input} && !ref $ti->{input};

make_path($req_dir, $res_dir);

my $id       = sprintf('%d-%d-%d', int(time), $$, int(rand(1_000_000)));
my $req_file = "$req_dir/$id.json";
my $res_file = "$res_dir/$id.json";

my %request = (
    id      => $id,
    agent   => $agent,
    session => $session,
    tool    => $tool,
    target  => substr($target, 0, 300),
    cwd     => defined $in->{cwd} ? $in->{cwd} : '',
    at      => int(time),
    timeout => $timeout,
);
$request{questions} = $questions if $questions;
$request{plan} = substr($plan, 0, 60_000) if defined $plan;
write_json($req_file, \%request);
system('/usr/bin/notifyutil', '-p', 'io.github.phhrt.phare.agent.permission');

my $deadline = time + $timeout;
while (time < $deadline) {
    if (-e $res_file) {
        my $res = eval { read_json($res_file) };
        unlink $req_file, $res_file;
        my $decision = ref $res eq 'HASH' ? ($res->{decision} // '') : '';
        if ($is_question && $decision eq 'answer' && ref $res->{answers} eq 'HASH') {
            # Réponses par texte de question ; on renvoie les questions telles quelles avec les réponses.
            my %answers;
            for my $q (@$questions) {
                next unless ref $q eq 'HASH' && defined $q->{question};
                my $a = $res->{answers}{ $q->{question} };
                $answers{ $q->{question} } = $a if defined $a && !ref $a && length $a;
            }
            if (%answers) {
                print JSON::PP->new->utf8->canonical->encode({
                    hookSpecificOutput => {
                        hookEventName      => 'PreToolUse',
                        permissionDecision => 'allow',
                        updatedInput       => { questions => $questions, answers => \%answers },
                    },
                });
            }
        } elsif ($is_plan && $decision eq 'approve') {
            # Plan accepté : on renvoie l'entrée telle quelle (plan et chemin du fichier), comme le demande la doc.
            print JSON::PP->new->utf8->canonical->encode({
                hookSpecificOutput => {
                    hookEventName      => 'PreToolUse',
                    permissionDecision => 'allow',
                    updatedInput       => $ti,
                },
            });
        } elsif ($is_plan && $decision eq 'revise') {
            # Continuer à planifier : refus, avec la remarque transmise à Claude.
            my $feedback = defined $res->{feedback} && !ref $res->{feedback} ? $res->{feedback} : '';
            $feedback =~ s/^\s+|\s+$//g;
            my $reason = length $feedback
                ? "L'utilisateur n'accepte pas encore ce plan (réponse donnée dans Phare). Reste en mode plan et révise-le : $feedback"
                : "L'utilisateur n'accepte pas encore ce plan (réponse donnée dans Phare). Reste en mode plan et demande-lui ce qu'il faut changer.";
            print JSON::PP->new->utf8->canonical->encode({
                hookSpecificOutput => {
                    hookEventName            => 'PreToolUse',
                    permissionDecision       => 'deny',
                    permissionDecisionReason => $reason,
                },
            });
        } elsif (!$is_question && !$is_plan && ($decision eq 'allow' || $decision eq 'deny')) {
            my %d = (behavior => $decision);
            $d{message} = 'Refusé dans Phare' if $decision eq 'deny';
            print JSON::PP->new->utf8->canonical->encode({
                hookSpecificOutput => {
                    hookEventName => 'PermissionRequest',
                    decision      => \%d,
                },
            });
        }
        finish();
    }
    sleep 0.2;
}
unlink $req_file, $res_file;
finish();

# Prévient l'île que la demande est close (réponse, terminal ou délai dépassé) : la carte disparaît.
sub finish {
    system('/usr/bin/notifyutil', '-p', 'io.github.phhrt.phare.agent.permission');
    exit 0;
}

# Phare tourne-t-elle, et la fonction est-elle activée (réglage « Agents IA ») ?
sub island_wants_decisions {
    return 0 if system('/usr/bin/pgrep -x Phare >/dev/null 2>&1') != 0;
    my $value = `/usr/bin/defaults read io.github.phhrt.phare agentPermissions 2>/dev/null`;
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
