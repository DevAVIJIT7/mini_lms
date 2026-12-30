require "omniauth"
require "omniauth-saml"
require "onelogin/ruby-saml"

OmniAuth.config.allowed_hosts = ["localhost"]

metadata_path = Rails.root.join(
  "config/saml/keycloak_idp_metadata.xml"
)

unless metadata_path.exist?
  raise "Keycloak SAML metadata not found: #{metadata_path}"
end

idp_metadata = OneLogin::RubySaml::IdpMetadataParser
  .new
  .parse_to_hash(metadata_path.read)

Rails.application.config.middleware.use OmniAuth::Builder do
  # Existing Mini-AMS OIDC provider
  provider(
    :openid_connect,
    name: :mini_ams,
    issuer: "http://localhost:4000",
    discovery: false,
    scope: %i[openid profile email],
    response_type: :code,
    uid_field: "sub",
    client_options: {
      identifier: ENV.fetch("MINI_AMS_CLIENT_ID"),
      secret: ENV.fetch("MINI_AMS_CLIENT_SECRET"),
      redirect_uri: "http://localhost:3000/auth/mini_ams/callback",
      authorization_endpoint: "http://localhost:4000/oauth/authorize",
      token_endpoint: "http://localhost:4000/oauth/token",
      userinfo_endpoint: "http://localhost:4000/oauth/userinfo",
      jwks_uri: "http://localhost:4000/oauth/discovery/keys"
    }
  )

  # New Keycloak SAML provider
  provider(
    :saml,
    idp_metadata.merge(
      assertion_consumer_service_url:
        "http://localhost:3000/auth/saml/callback",

      sp_entity_id:
        "http://localhost:3000/auth/saml/metadata",

      name_identifier_format:
        "urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress",

      uid_attribute: "email",

      attribute_statements: {
        email: ["email"],
        first_name: ["firstName"],
        last_name: ["lastName"]
      },

      security: {
        authn_requests_signed: false,
        logout_requests_signed: false,
        logout_responses_signed: false,
        metadata_signed: false,
        digest_method: XMLSecurity::Document::SHA256,
        signature_method: XMLSecurity::Document::RSA_SHA256
      },

      allowed_clock_drift: 5
    )
  )
end