defmodule App.Accounts.User do
  use Ecto.Schema

  import Ecto.Changeset

  schema "users" do
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :password_hash, :string, redact: true

    # "owner" for the first account, "member" for later ones, "demo" for the user without an account.
    field :role, :string, default: "member"
    # Sessions of an earlier version have ended.
    field :session_version, :integer, default: 1
  end

  def changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :password])
    |> update_change(:email, &normal_email/1)
    |> validate_required(:email,
      message: "Enter a full email address. For example ada@home.example."
    )
    |> validate_format(:email, ~r/^[^\s@]+@[^\s@]+$/,
      message: "Enter a full email address. For example ada@home.example."
    )
    |> validate_length(:email,
      max: 254,
      message: "That email address is too long. It can have 254 characters."
    )
    |> validate_required(:password, message: "The password needs 10 to 200 characters.")
    |> validate_length(:password,
      min: 10,
      max: 200,
      count: :codepoints,
      message: "The password needs 10 to 200 characters."
    )
    |> unique_constraint(:email,
      message:
        "There is an account with this email address already. Log in instead, or use another address."
    )
    |> unique_constraint(:role)
  end

  def normal_email(email), do: email |> String.trim() |> String.downcase()
end
