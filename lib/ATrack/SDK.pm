package ATrack::SDK;

use strict;
use warnings;

use ATrack::SDK::Context qw(merge_context);
use ATrack::SDK::Storage::Memory;
use ATrack::SDK::Transport::Default;
use ATrack::SDK::Version qw($SDK_VERSION);
use Digest::MD5 qw(md5_hex);
use JSON::PP qw(encode_json decode_json);
use Time::HiRes qw(time);

sub new {
    my ($class, %args) = @_;

    my $public_key = $args{public_key}
      or die "ATrack::SDK requires public_key";

    my $self = bless {
        public_key => $public_key,
        geo => $args{geo},
        init_endpoint => $args{init_endpoint} // '/init',
        attributes_endpoint => $args{attributes_endpoint} // '/attributes',
        event_endpoint => $args{event_endpoint} // '/event',
        storage_key => $args{storage_key} // "a-track:$public_key",
        init => $args{init} // {},
        storage => $args{storage} // ATrack::SDK::Storage::Memory->new(),
        transport => $args{transport} // ATrack::SDK::Transport::Default->new(
            public_key => $public_key,
            geo => $args{geo},
        ),
        state => undef,
    }, $class;

    return $self;
}

sub init {
    my ($self, $payload) = @_;
    $payload ||= {};
    $self->_load_state();

    my $user = ref($payload->{user}) eq 'HASH' ? $payload->{user} : {};

    return $self->_upsert_init(
        uuid => $user->{uuid},
        attributes => ref($user->{attributes}) eq 'HASH' ? $user->{attributes} : {},
        context => merge_context($self->{init}, $payload),
        mode => 'merge',
    );
}

sub set_attributes {
    my ($self, $attributes, $replace) = @_;
    $attributes ||= {};
    $replace ||= 0;

    $self->_load_state();

    my $uuid = $self->get_uuid() || _create_uuid();
    if (!$self->{state} || $self->{state}{uuid} ne $uuid) {
        $self->_upsert_init(uuid => $uuid);
    }

    my $profile = ref($self->{state}{profile}) eq 'HASH' ? $self->{state}{profile} : {};
    my $timestamp = _now_iso();
    my $next_profile = {
        uuid => $uuid,
        attributes => _merge_attributes($profile->{attributes}, $attributes, $replace),
        createdAt => $profile->{createdAt} || $timestamp,
        updatedAt => $timestamp,
    };

    $self->{transport}->send($self->{attributes_endpoint}, {
        sdkVersion => $SDK_VERSION,
        uuid => $uuid,
        mode => $replace ? 'replace' : 'merge',
        attributes => $attributes,
        profile => $next_profile,
    });

    $self->{state} = {
        uuid => $uuid,
        profile => $next_profile,
        context => $self->{state}{context} || $self->{init} || {},
    };
    $self->_persist_state();

    return $next_profile;
}

sub track {
    my ($self, $payload) = @_;
    $payload ||= {};
    $self->_load_state();

    my $event = $payload->{event};
    die "ATrack::SDK requires event name" if !defined($event) || $event eq '';

    my $uuid = $payload->{uuid} || $self->get_uuid() || _create_uuid();
    if (!$self->{state} || $self->{state}{uuid} ne $uuid) {
        $self->_upsert_init(uuid => $uuid);
    }

    my $context = merge_context($self->{state}{context} || {}, $payload->{context} || {});

    $self->{transport}->send($self->{event_endpoint}, {
        sdkVersion => $SDK_VERSION,
        uuid => $uuid,
        event => $event,
        attributes => ref($payload->{attributes}) eq 'HASH' ? $payload->{attributes} : {},
        timestamp => $payload->{timestamp} || _now_iso(),
        context => $context,
    });

    return 1;
}

sub reset {
    my ($self) = @_;
    $self->{state} = undef;
    $self->{storage}->remove($self->{storage_key});
    return 1;
}

sub get_uuid {
    my ($self) = @_;
    return $self->{state} ? $self->{state}{uuid} : undef;
}

sub get_user {
    my ($self) = @_;
    return $self->{state} ? $self->{state}{profile} : undef;
}

sub get_profile {
    my ($self) = @_;
    return $self->{state} ? $self->{state}{profile} : undef;
}

sub build_init_payload {
    shift if @_ && !ref($_[0]);
    return ATrack::SDK::Context::build_init_payload(@_);
}

sub _upsert_init {
    my ($self, %args) = @_;
    $self->_load_state();

    my $previous = $self->{state} || {};
    my $previous_profile = ref($previous->{profile}) eq 'HASH' ? $previous->{profile} : {};
    my $uuid = $args{uuid} || $previous->{uuid} || _create_uuid();
    my $mode = $args{mode} || 'merge';
    my $next_context = merge_context($previous->{context} || {}, $args{context} || $self->{init} || {});
    my $next_attributes = _merge_attributes($previous_profile->{attributes}, $args{attributes}, $mode eq 'replace');
    my $timestamp = _now_iso();
    my $profile = {
        uuid => $uuid,
        attributes => $next_attributes,
        createdAt => $previous_profile->{createdAt} || $timestamp,
        updatedAt => $timestamp,
    };
    my $is_new_user = !$previous->{uuid} || $previous->{uuid} ne $uuid ? JSON::PP::true : JSON::PP::false;

    $self->{transport}->send($self->{init_endpoint}, {
        sdkVersion => $SDK_VERSION,
        uuid => $uuid,
        isNewUser => $is_new_user,
        mode => $mode,
        context => $next_context,
        attributes => $next_attributes,
        profile => $profile,
    });

    my $result = {
        uuid => $uuid,
        isNewUser => $is_new_user,
        profile => $profile,
    };

    $self->{state} = {
        uuid => $uuid,
        profile => $profile,
        context => $next_context,
    };
    $self->_persist_state();

    return $result;
}

sub _load_state {
    my ($self) = @_;
    return if $self->{state};

    my $raw = $self->{storage}->get($self->{storage_key});
    return if !defined $raw || $raw eq '';

    my $decoded;
    eval { $decoded = decode_json($raw); 1 } or do {
        $self->{storage}->remove($self->{storage_key});
        return;
    };

    $self->{state} = $decoded if ref($decoded) eq 'HASH';
}

sub _persist_state {
    my ($self) = @_;
    return if !$self->{state};
    $self->{storage}->set($self->{storage_key}, encode_json($self->{state}));
}

sub _merge_attributes {
    my ($current, $incoming, $replace) = @_;
    $current = ref($current) eq 'HASH' ? $current : {};
    $incoming = ref($incoming) eq 'HASH' ? $incoming : {};
    return { %{$incoming} } if $replace;
    return { %{$current}, %{$incoming} };
}

sub _create_uuid {
    my $seed = join ':', rand(), $$, time(), {} . '';
    my $hex = md5_hex($seed . rand());
    substr($hex, 12, 1, '4');
    substr($hex, 16, 1, sprintf('%x', (hex(substr($hex, 16, 1)) & 0x3) | 0x8));
    return join '-', substr($hex, 0, 8), substr($hex, 8, 4), substr($hex, 12, 4), substr($hex, 16, 4), substr($hex, 20, 12);
}

sub _now_iso {
    my $seconds = time();
    my $whole = int($seconds);
    my $millis = int(($seconds - $whole) * 1000);
    my @gmt = gmtime($whole);
    return sprintf(
        '%04d-%02d-%02dT%02d:%02d:%02d.%03dZ',
        $gmt[5] + 1900, $gmt[4] + 1, $gmt[3], $gmt[2], $gmt[1], $gmt[0], $millis
    );
}

1;
