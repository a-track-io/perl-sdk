package ATrack::SDK::Storage::Memory;

use strict;
use warnings;

sub new {
    my ($class) = @_;
    return bless { store => {} }, $class;
}

sub get {
    my ($self, $key) = @_;
    return $self->{store}{$key};
}

sub set {
    my ($self, $key, $value) = @_;
    $self->{store}{$key} = $value;
    return 1;
}

sub remove {
    my ($self, $key) = @_;
    delete $self->{store}{$key};
    return 1;
}

1;
