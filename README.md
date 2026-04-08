# A-Track Perl SDK

Analytics SDK for Perl services and backend applications.

## Features

- initialization with a `public_key`
- automatic `uuid` generation when one is not provided
- support for your own `uuid` during initialization
- user attribute create/update flow
- user event delivery
- in-memory storage by default, with pluggable storage support
- Perl-friendly request context helpers
- no mandatory external dependencies

## Geo-based API routing

The SDK sends requests to:

- `https://api.a-track.io` by default
- `https://<geo>.api.a-track.io` when `geo` is provided

Authentication/project routing header:

- `x-a-track-key: <public_key>`

Default endpoints:

- `/init`
- `/attributes`
- `/event`

## Basic usage

```perl
use ATrack::SDK;

my $sdk = ATrack::SDK->new(
  public_key => 'pub_xxxxx',
  geo => 'fra',
);

$sdk->init({
  user => {
    uuid => 'server-user-42',
  },
});

$sdk->track({
  event => 'order_created',
  attributes => {
    orderId => 'ord_123',
    total => 149,
  },
});
```

## Generated uuid and later tracking

You can initialize without passing a user uuid, let the SDK generate one, and then read it back:

```perl
my $result = $sdk->init();
my $uuid_from_init = $result->{uuid};
my $current_user = $sdk->get_user();
my $same_uuid = $current_user->{uuid};
```

Later, anywhere else in your code, you can track an event with that explicit uuid:

```perl
$sdk->track({
  uuid => $uuid_from_init,
  event => 'job_processed',
  attributes => {
    source => 'worker',
  },
});
```

You can also read the current initialized user at any time:

```perl
my $current_user = $sdk->get_user();
```

## Suggested backend contract

`POST /init`

```json
{
  "sdkVersion": "0.1.0",
  "uuid": "0d54...",
  "isNewUser": true,
  "mode": "merge",
  "context": {},
  "attributes": {},
  "profile": {}
}
```

`POST /attributes`

```json
{
  "sdkVersion": "0.1.0",
  "uuid": "0d54...",
  "mode": "merge",
  "attributes": {
    "plan": "business"
  },
  "profile": {}
}
```

`POST /event`

```json
{
  "sdkVersion": "0.1.0",
  "uuid": "0d54...",
  "event": "invoice_paid",
  "attributes": {},
  "timestamp": "2026-04-08T12:00:00.000Z",
  "context": {}
}
```
