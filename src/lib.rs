use std::{borrow::Cow, future::Future};

use serde::{Deserialize, Deserializer, Serialize, Serializer, de};

/// Upstream contract metadata, not a declaration of a published plugin operation.
#[derive(Debug)]
pub struct Operation {
    pub name: &'static str,
    pub operation_id: Option<&'static str>,
    pub method: &'static str,
    pub path: &'static str,
    pub statuses: &'static [u16],
}

/// Relative HTTP request. Each path and query value is unencoded; transport must encode each
/// component separately and send it to the configured endpoint, never to a contract-provided host.
pub struct Request<'a> {
    pub operation: &'static Operation,
    pub path: Vec<Cow<'a, str>>,
    pub query: Vec<(&'static str, Cow<'a, str>)>,
    pub json: Option<Vec<u8>>,
}

/// Response status and bytes, read within the transport's response limit.
pub struct Response {
    pub status: u16,
    pub body: Vec<u8>,
}

/// The plugin owns endpoint selection, authentication, trace propagation, HTTP policy and limits.
/// Return bounded bytes for documented error statuses as well as successful responses. Treat
/// connection failures, redirects refused by policy and oversized responses as transport errors.
pub trait Transport: Sync {
    type Error;

    fn send(
        &self,
        request: Request<'_>,
    ) -> impl Future<Output = Result<Response, Self::Error>> + Send;
}

#[doc(hidden)]
pub fn safe_segment(value: &str) -> bool {
    !value.is_empty()
        && value.len() <= 4096
        && !matches!(value, "." | "..")
        && !value.contains(['/', '\\', '%'])
        && !value.chars().any(char::is_control)
}

#[doc(hidden)]
pub fn present<'de, D, T>(deserializer: D) -> Result<Option<T>, D::Error>
where
    D: Deserializer<'de>,
    T: Deserialize<'de>,
{
    T::deserialize(deserializer).map(Some)
}

#[doc(hidden)]
pub fn required_nullable<'de, D, T>(deserializer: D) -> Result<Option<T>, D::Error>
where
    D: Deserializer<'de>,
    T: Deserialize<'de>,
{
    Option::<T>::deserialize(deserializer)
}

#[doc(hidden)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Bool<const VALUE: bool>;

impl<const VALUE: bool> Bool<VALUE> {
    pub fn as_str(&self) -> &'static str {
        if VALUE { "true" } else { "false" }
    }
}

impl<const VALUE: bool> Serialize for Bool<VALUE> {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_bool(VALUE)
    }
}

impl<'de, const VALUE: bool> Deserialize<'de> for Bool<VALUE> {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        if bool::deserialize(deserializer)? == VALUE {
            Ok(Self)
        } else {
            Err(de::Error::custom("unexpected boolean literal"))
        }
    }
}
