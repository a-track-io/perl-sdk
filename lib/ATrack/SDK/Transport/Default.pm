package ATrack::SDK::Transport::Default;

use strict;
use warnings;

use HTTP::Tiny;
use JSON::PP qw(encode_json);

sub new {
    my ($class, %args) = @_;
    my $public_key = $args{public_key}
      or die "ATrack::SDK::Transport::Default requires public_key";

    return bless {
        public_key => $public_key,
        geo => $args{geo},
        http => HTTP::Tiny->new(),
    }, $class;
}

sub send {
    my ($self, $path, $body) = @_;
    my $url = _resolve_api_origin($self->{geo}) . $path;

    my $response = $self->{http}->post($url, {
        headers => {
            'content-type' => 'application/json',
            'x-a-track-key' => $self->{public_key},
        },
        content => encode_json($body || {}),
    });

    die sprintf('ATrack::SDK request failed: %s', $response->{status} // 'unknown')
      if !$response->{success};

    return 1;
}

sub _resolve_api_origin {
    my ($geo) = @_;
    return defined($geo) && $geo ne ''
      ? "https://$geo.api.a-track.io"
      : 'https://api.a-track.io';
}

1;
