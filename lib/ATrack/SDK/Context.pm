package ATrack::SDK::Context;

use strict;
use warnings;
use Exporter 'import';

our @EXPORT_OK = qw(build_init_payload merge_context);

sub merge_context {
    my ($base, $extra) = @_;
    $base = ref($base) eq 'HASH' ? $base : {};
    $extra = ref($extra) eq 'HASH' ? $extra : {};

    my $base_user = ref($base->{user}) eq 'HASH' ? $base->{user} : {};
    my $extra_user = ref($extra->{user}) eq 'HASH' ? $extra->{user} : {};

    return {
        url => {
            %{ ref($base->{url}) eq 'HASH' ? $base->{url} : {} },
            %{ ref($extra->{url}) eq 'HASH' ? $extra->{url} : {} },
        },
        client => {
            %{ ref($base->{client}) eq 'HASH' ? $base->{client} : {} },
            %{ ref($extra->{client}) eq 'HASH' ? $extra->{client} : {} },
        },
        user => {
            %{$base_user},
            %{$extra_user},
            attributes => {
                %{ ref($base_user->{attributes}) eq 'HASH' ? $base_user->{attributes} : {} },
                %{ ref($extra_user->{attributes}) eq 'HASH' ? $extra_user->{attributes} : {} },
            },
        },
    };
}

sub build_init_payload {
    my (%args) = @_;

    return {
        url => {
            raw => $args{url},
            referer => $args{referer},
        },
        client => {
            ipAddress => $args{ipAddress},
            userAgent => $args{userAgent},
            locale => $args{locale},
            timezone => $args{timezone},
            timezoneOffsetMinutes => $args{timezoneOffsetMinutes},
            language => $args{language},
            platform => $args{platform},
        },
        user => {
            uuid => $args{uuid},
            attributes => ref($args{userAttributes}) eq 'HASH' ? $args{userAttributes} : {},
        },
    };
}

1;
