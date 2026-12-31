# Dart portability

Expose a versioned JSON contract to React. Keep transport separate from the codec. React can host the Flutter surface and exchange plain data. Confirm whether a separate JS-callable domain API is required before promising one.

Use string IDs to preserve leading zeros and large values. Specify missing versus null behavior per field. Reject unsupported versions and invalid required fields with stable error codes and field paths. Avoid platform-specific dates, enum ordinals, NaN and Infinity. Treat untrusted messages as input. For cross-window messaging verify origin and sender and use an explicit target origin.

Share fixtures between Dart and the host. Round-trip Unicode, a large string ID and optional fields. Exercise invalid version and malformed payload cases. Compare decoded values independent of key order. Report host integration unverified until exercised in a real host.
