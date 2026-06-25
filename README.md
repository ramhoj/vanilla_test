# vanilla-test

A Rails sandbox exploring a searchable user-select picker built with plain ERB
views, lightweight Rails view helpers, and a single [Stimulus](https://stimulus.hotwired.dev)
controller. No static typing, no component rendering library — just vanilla Rails.

The picker is a reusable `shared/_select` partial: a button opens a popover with a
search field, and the `users` endpoint streams matching options into the results
list as HTML fragments.

## Running locally

```sh
bin/setup              # install gems, create & seed the database
bin/rails server       # start the dev server at http://localhost:3000
bin/rails test         # run tests
bin/rails test:system  # run system tests
```

## Sorbet + Phlex compared to vanilla Rails: a side-by-side

Two branches render the same feature — a searchable, popover-based user
picker with the exact same HTML, CSS, and Stimulus controller. One is built from
Sorbet-typed Phlex components; the other from plain ERB.

> The Sorbet demo is flawless from a Sorbet and Phlex perspective. This isn't a
> critique of that work — it's a question about what we'd be signing up for if we
> made an OOP-first, typed rendering pipeline the _default_ way we build views.

### By the numbers

Same pixels, same behavior, same tests passing. Only the rendering approach differs.

|                                                     | Sorbet + Phlex | Vanilla ERB |     Delta |
| --------------------------------------------------- | -------------: | ----------: | --------: |
| Rendering-layer files                               |             11 |           4 |  **−64%** |
| Rendering-layer lines                               |            305 |          67 |  **−78%** |
| Rendering-layer bytes                               |          7,367 |       2,215 |  **−70%** |
| Controllers + model lines                           |             61 |          32 |  **−48%** |
| Type-check infra files (`sorbet/`, `bin/srb`, RBIs) |           136+ |           0 | **-100%** |

The single biggest Phlex object, `select.rb` (1,918 bytes), is on its own **86% of
the size of the entire vanilla view layer** (2,215 bytes). That is the
"as-many-tokens-individually-as-the-whole-ERB-version" problem, measured.

Shared and unchanged across both: `select_controller.js` (the one place real
behavior lives), `application.css`, and the route.

### The same component, both ways

Same rendered HTML, same Stimulus controller, same CSS. Below is **every file you
have to write and wire up** to get there — first the typed Phlex tree, then the
vanilla one.

#### Phlex + Sorbet: the entire tree

Eleven Ruby files for the rendering, the controllers and model that
feed them, the wiring to autoload and type-check it all, and the generated Sorbet
RBI tree behind it:

```text
app/
├── components/
│   ├── base.rb
│   ├── button.rb
│   ├── dropdown.rb
│   ├── select.rb
│   ├── select/item.rb
│   ├── selectable.rb
│   ├── user_select.rb
│   ├── user_select/item.rb
│   └── user_select/results.rb
├── views/
│   ├── base.rb
│   └── home/index.rb
├── controllers/
│   ├── home_controller.rb
│   └── users_controller.rb
└── models/user.rb
config/
├── initializers/phlex.rb   # declare Views/Components namespaces + push autoload dirs
├── application.rb          # + 2 autoload/eager_load lines for app/components
└── importmap.rb            # + a glob to pin every component's JS
sorbet/                     # 136 files: config + generated RBIs
bin/{srb,srb-rbi,tapioca}   # type-check + RBI generation entrypoints
Gemfile                     # + phlex, phlex-rails, sorbet, sorbet-runtime, tapioca
```

##### `app/components/base.rb`

```ruby
module Components
  class Base < Phlex::HTML
    # Include any helpers you want to be available across all components
    include Phlex::Rails::Helpers::Routes

    if Rails.env.development?
      def before_template
        comment { "Before #{self.class.name}" }
        super
      end
    end
  end
end
```

##### `app/components/button.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "phlex"
require "sorbet-runtime"

module Components
  class Button < Base
    extend T::Sig

    sig { params(label: String, attributes: T.untyped).void }
    def initialize(label:, attributes: {})
      @label = T.let(label, String)
      @attributes = T.let(attributes, T.untyped)
    end

    sig { void }
    def view_template
      button(**@attributes, type: "button", class: "ui-button") do
        plain @label
      end
    end
  end
end
```

##### `app/components/dropdown.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "phlex"
require "sorbet-runtime"

module Components
  class Dropdown < Base
    extend T::Sig

    sig { params(label: String, panel_data: T.untyped, trigger_data: T.untyped).void }
    def initialize(label:, panel_data: {}, trigger_data: {})
      @label = T.let(label, String)
      @id = T.let("dropdown-#{SecureRandom.hex(4)}", String)
      @panel_data = T.let(panel_data, T.untyped)
      @trigger_data = T.let(trigger_data, T.untyped)
    end

    sig { params(blk: T.proc.void).void }
    def view_template(&blk)
      render Button.new(
        label: @label,
        attributes: {
          popovertarget: @id,
          style: "anchor-name: --#{@id}",
          data: @trigger_data,
        },
      )

      div(
        id: @id,
        popover: "",
        class: "dropdown__panel",
        style: "position-anchor: --#{@id}",
        data: @panel_data,
      ) do
        yield
      end
    end
  end
end
```

##### `app/components/select.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "phlex"
require "sorbet-runtime"

module Components
  class Select < Base
    extend T::Sig

    sig do
      params(
        label: String,
        results_path: String,
        placeholder: String,
        empty_state_text: String,
        selected: T.nilable(Selectable),
      ).void
    end
    def initialize(label:, results_path:, placeholder: "Search", empty_state_text: "No results", selected: nil)
      @label = T.let(label, String)
      @results_path = T.let(results_path, String)
      @placeholder = T.let(placeholder, String)
      @empty_state_text = T.let(empty_state_text, String)
      @selected = T.let(selected, T.nilable(Selectable))
    end

    sig { void }
    def view_template
      button_label = @selected ? @selected.label : @label

      div(data: { controller: "select", select_results_path_value: @results_path, select_selected_value: @selected&.value }) do
        render Dropdown.new(
          label: button_label,
          trigger_data: { select_target: "trigger" },
          panel_data: {
            select_target: "panel",
            action: "toggle->select#handleToggle"
          }
        ) do
          form(action: @results_path, method: "get", class: "select-picker__search-form", data: { select_target: "form" }) do
            input(
              type: "search",
              name: "q",
              value: "",
              placeholder: @placeholder,
              autocomplete: "off",
              autofocus: true,
              class: "select-picker__search",
              data: { select_target: "search", action: "input->select#search" },
            )
          end

          div(class: "select-picker__results", data: { select_target: "results" }) do
            div(class: "select-picker__empty") do
              plain @empty_state_text
            end
          end
        end
      end
    end
  end
end
```

##### `app/components/select/item.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "phlex"
require "sorbet-runtime"

module Components
  class Select < Base
    class Item < Base
      extend T::Sig

      sig { params(selectable: Selectable).void }
      def initialize(selectable:)
        @selectable = T.let(selectable, Selectable)
      end

      sig { params(blk: T.proc.void).void }
      def view_template(&blk)
        button(
          type: "button",
          class: "select-picker__item",
          data: {
            action: "click->select#select",
            select_label_param: @selectable.label,
            select_value_param: @selectable.value,
          }
        ) { yield }
      end
    end
  end
end
```

##### `app/components/selectable.rb`

```ruby
# typed: strict

module Components
  module Selectable
    extend T::Sig
    extend T::Helpers

    interface!

    sig { abstract.returns(String) }
    def label; end

    sig { abstract.returns(String) }
    def value; end
  end
end
```

##### `app/components/user_select.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "phlex"
require "sorbet-runtime"

module Components
  class UserSelect < Base
    extend T::Sig

    sig { params(label: String, selected: T.nilable(User)).void }
    def initialize(label: "Choose a user", selected: nil)
      @label = T.let(label, String)
      @selected = T.let(selected, T.nilable(User))
    end

    sig { void }
    def view_template
      render Select.new(
        label: @label,
        results_path: users_path,
        placeholder: "Search users",
        empty_state_text: "Search to load users",
        selected: @selected,
      )
    end
  end
end
```

##### `app/components/user_select/item.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "sorbet-runtime"

module Components
  class UserSelect < Base
    class Item < Base
      extend T::Sig

      sig { params(user: User).void }
      def initialize(user:)
        @user = T.let(user, User)
      end

      sig { void }
      def view_template
        render Components::Select::Item.new(selectable: @user) do
          span(class: "user-option__name") { plain @user.name }
          span(class: "user-option__email") { plain @user.email }
        end
      end
    end
  end
end
```

##### `app/components/user_select/results.rb`

```ruby
#!/usr/bin/env ruby
# typed: strict

require "sorbet-runtime"

module Components
  class UserSelect < Base
    class Results < Base
      extend T::Sig

      sig { params(users: T::Array[User]).void }
      def initialize(users:)
        @users = T.let(users, T::Array[User])
      end

      sig { void }
      def view_template
        if @users.empty?
          div(class: "select-picker__empty") { plain "No users found" }
        else
          @users.each { |user| render Item.new(user: user) }
        end
      end
    end
  end
end
```

##### `app/views/base.rb`

```ruby
# frozen_string_literal: true

class Views::Base < Components::Base
  include Components
  # The `Views::Base` is an abstract class for all your views.

  # By default, it inherits from `Components::Base`, but you
  # can change that to `Phlex::HTML` if you want to keep views and
  # components independent.

  # More caching options at https://www.phlex.fun/components/caching
  def cache_store = Rails.cache
end
```

##### `app/views/home/index.rb`

```ruby
# typed: strict

module Views
  module Home
    class Index < Views::Base
      extend T::Sig

      sig { params(user: T.nilable(User)).void }
      def initialize(user:)
        @user = T.let(user, T.nilable(User))
      end

      sig { void }
      def view_template
        div(class: "home-page") do
          h1(class: "home-page__title") { "Select Picker Prototype" }
          p(class: "home-page__lead") { "Phlex renders the shell, Stimulus opens and searches, and the users endpoint streams the options." }
          render UserSelect.new(selected: @user)
        end
      end
    end
  end
end
```

##### The controllers and model

```ruby
# app/controllers/home_controller.rb
# typed: strict

require "sorbet-runtime"

class HomeController < ApplicationController
  extend T::Sig

  sig { void }
  def index
    render Views::Home::Index.new(user: User.first)
  end
end
```

```ruby
# app/controllers/users_controller.rb
# typed: strict

require "sorbet-runtime"

class UsersController < ApplicationController
  extend T::Sig

  layout false

  sig { void }
  def index
    users = T.let(User.search(search_term).limit(20).to_a, T::Array[User])
    render Components::UserSelect::Results.new(users:)
  end

  private

  sig { returns(T.nilable(String)) }
  def search_term
    T.cast(params[:q], T.nilable(String))&.strip
  end
end
```

```ruby
# app/models/user.rb
# typed: strict

require "sorbet-runtime"

class User < ApplicationRecord
  extend T::Sig
  include Components::Selectable

  validates :name, presence: true
  validates :email, presence: true, uniqueness: true

  sig { override.returns(String) }
  def label = name

  sig { override.returns(String) }
  def value = id.to_s

  sig { params(term: T.nilable(String)).returns(ActiveRecord::Relation) }
  def self.search(term)
    normalized_term = T.let(term&.strip, T.nilable(String))

    return all.order(:name) if normalized_term.blank?

    pattern = "%#{normalized_term.downcase}%"
    where("lower(name) LIKE :pattern OR lower(email) LIKE :pattern", pattern: pattern).order(:name)
  end
end
```

##### The wiring that makes it load

```ruby
# config/initializers/phlex.rb
# frozen_string_literal: true

module Views
end

module Components
  extend Phlex::Kit
end

Rails.autoloaders.main.push_dir(
  Rails.root.join("app/views"), namespace: Views
)

Rails.autoloaders.main.push_dir(
  Rails.root.join("app/components"), namespace: Components
)
```

```ruby
# config/application.rb (additions)
config.autoload_paths << Rails.root.join("app/components")
config.eager_load_paths << Rails.root.join("app/components")
```

```ruby
# config/importmap.rb (addition)
Dir.glob(Rails.root.join("app/components/**/*.js")).each do |file|
  relative = Pathname.new(file).relative_path_from(Rails.root.join("app/components"))
  name = relative.to_s.delete_suffix(".js").gsub("/", "_")
  pin "controllers/#{name}", to: relative.to_s
end
```

```ruby
# Gemfile (additions)
gem "phlex"
gem "phlex-rails"
gem "sorbet"
gem "sorbet-runtime"
gem "tapioca", require: false
```

…on top of the 136-file `sorbet/` directory and the `bin/srb`, `bin/srb-rbi`, and
`bin/tapioca` entrypoints.

Roughly half of every typed file is ceremony — `sig do … end` blocks restating the
`initialize` signature right below them, `T.let` re-declarations that echo the
argument names, the `extend T::Sig` / `Base` / `require` plumbing. The markup is in
there; it's just wearing an OOP costume.

#### Vanilla: the entire tree

Four templates and three tiny Ruby files. No initializer, no autoload wiring, no
RBIs, no type-check binaries, no extra gems:

```text
app/
├── views/
│   ├── home/index.html.erb
│   ├── shared/_select.html.erb
│   └── users/
│       ├── index.html.erb
│       └── _user.html.erb
├── controllers/
│   ├── home_controller.rb
│   └── users_controller.rb
└── models/
    ├── user.rb
    └── concerns/user/searchable.rb
```

Exploded — every file in that tree, in full:

##### `app/views/home/index.html.erb`

```erb
<% content_for :title, "Select Picker Prototype" %>

<div class="home-page">
  <h1 class="home-page__title">Select Picker Prototype</h1>
  <p class="home-page__lead">ERB renders the shell, Stimulus opens and searches, and the users endpoint streams the options.</p>

  <%= render "shared/select",
        label: "Choose a user",
        results_path: users_path,
        placeholder: "Search users",
        empty_state_text: "Search to load users" %>
</div>
```

##### `app/views/shared/_select.html.erb`

```erb
<%# locals: (label:, results_path:, placeholder: "Search", empty_state_text: "No results", selected_label: nil, selected_value: nil) %>
<% dropdown_id = "dropdown-#{SecureRandom.hex(4)}" %>

<div
  data-controller="select"
  data-select-results-path-value="<%= results_path %>"
  data-select-selected-value="<%= selected_value %>"
>
  <button
    data-select-target="trigger"
    type="button"
    class="ui-button"
    popovertarget="<%= dropdown_id %>"
    style="anchor-name: --<%= dropdown_id %>"
  >
    <%= selected_label.presence || label %>
  </button>

  <div
    id="<%= dropdown_id %>"
    popover
    class="dropdown__panel"
    style="position-anchor: --<%= dropdown_id %>"
    data-select-target="panel"
    data-action="toggle->select#handleToggle"
  >
    <form data-select-target="form" action="<%= results_path %>" method="get" class="select-picker__search-form">
      <input
        type="search"
        name="q"
        placeholder="<%= placeholder %>"
        autocomplete="off"
        autofocus
        class="select-picker__search"
        data-select-target="search"
        data-action="input->select#search"
    ></form>

    <div data-select-target="results" class="select-picker__results">
      <div class="select-picker__empty"><%= empty_state_text %></div>
    </div>
  </div>
</div>
```

##### `app/views/users/index.html.erb`

```erb
<% if @users.any? %>
  <%= render @users %>
<% else %>
  <div class="select-picker__empty">No users found</div>
<% end %>
```

##### `app/views/users/_user.html.erb`

```erb
<button type="button" class="select-picker__item"
  data-action="click->select#select"
  data-select-label-param="<%= user.name %>"
  data-select-value-param="<%= user.id %>"
>
  <span class="user-option__name"><%= user.name %></span>
  <span class="user-option__email"><%= user.email %></span>
</button>
```

##### The controllers, model, and concern

```ruby
# app/controllers/home_controller.rb
class HomeController < ApplicationController
  def index
  end
end
```

```ruby
# app/controllers/users_controller.rb
class UsersController < ApplicationController
  layout false

  def index
    @users = User.search(params[:q]).limit(20)
  end
end
```

```ruby
# app/models/user.rb
class User < ApplicationRecord
  include Searchable

  validates :name, presence: true
  validates :email, presence: true, uniqueness: true
end
```

```ruby
# app/models/concerns/user/searchable.rb
module User::Searchable
  extend ActiveSupport::Concern

  class_methods do
    def search(term)
      term = term.to_s.strip

      if term.blank?
        all
      else
        where("lower(name) LIKE :pattern OR lower(email) LIKE :pattern", pattern: "%#{term.downcase}%")
      end.order(:name)
    end
  end
end
```

You can read each template top to bottom and see the HTML that ships. A designer who
has never written Ruby can edit them. There is no `render Dropdown.new(...)`
indirection to chase, no `plain` wrapper around text, no second file to open to find
out what the button looks like.

#### Same picker, file for file

| Concern                 | Phlex / Sorbet                                                        | Vanilla                                   |
| ----------------------- | --------------------------------------------------------------------- | ----------------------------------------- |
| Page                    | `Views::Home::Index` (23 lines)                                       | `home/index.html.erb` (12 lines)          |
| Search shell            | `Select` + `Dropdown` + `Button` (128 lines)                          | `shared/_select.html.erb` (43 lines)      |
| Result list             | `UserSelect::Results` (26 lines)                                      | `users/index.html.erb` (5 lines)          |
| One option              | `Select::Item` + `UserSelect::Item` (56 lines)                        | `users/_user.html.erb` (7 lines)          |
| "What can be selected?" | `Selectable` Sorbet `interface!` + `User` `override`s `label`/`value` | nothing — the partial takes plain strings |

The vanilla side isn't free — `shared/_select.html.erb` is a real 43 lines of
markup. It's just that those 43 lines hold the trigger, popover, search field, and
results container that Phlex spreads across three typed classes (128 lines), and
they read as the HTML they produce.

The `Selectable` interface is a tell. In the typed version, `User` has to
`include Components::Selectable` and `override` `label`/`value` so the renderer can
stay polymorphic. In the vanilla version that coupling evaporates: the generic
select speaks in plain `label`/`value` strings, and `users/_user.html.erb` knows
it's rendering a user. Markup-specific knowledge lives in markup; the model stays a
model.

### "But you lose the types"

While I haven't personally been helped by typing, I won't argue that it can't help.
I'm sure there are situations where typing would have been helpful. That's not what
I worry about — I worry about what we'd give up.

My (limited) experience is that typing sort of creates the need for itself. The
harder the code is to read and the more contrived abstractions there are, the
more typing is needed to allow static tooling to create the guardrails that become
necessary to keep humans and agents from going wrong when the intuitive
understanding suffers.

I think this comparison is a good example. If we spread the markup across multiple
Ruby classes, I'd lose the intuitive understanding and be a lot more reliant on
tooling to avoid introducing bugs. However, not everything is a typing bug,
or a bug at all. The more code we write that "works" but we don't really understand,
the harder it will be for both humans and agents to maintain and extend effectively.

Ruby classes are not simple — they're super powerful, and that power is exactly the
right tool for domain modeling. To me HTML is the opposite. It's elegant and simple
precisely because it's just a markup language. I'm afraid that reaching for something
as powerful as a Ruby class to _describe markup_ does more harm than good.

### AI readability

We talk about agents like they're free, but they pay the context cost too. To
understand this picker, an agent (or a human) reading the Phlex version has to
load and hold **11 files across nested namespaces** — `Components::Select::Item`,
`Components::UserSelect::Results`, the `Selectable` interface — and reconstruct the
final HTML in its head from `render X.new(...)` calls. The vanilla version _is_ the
HTML: 4 short templates, read top to bottom.

More objects, more files, more tokens, more indirection to resolve before you can
answer "what does this render?" — that's a tax on every future change, human or
agent.

I'm the first to call out long domain logic procedures and ask for them to be
refactored into proper abstractions. My experience is that this doesn't map well
to markup, thus I argue that a different approach is needed between the two.

My experience with class-abstracted markup layers is that they lead to over-engineering,
rigid abstractions, and less designer involvement. It takes us further from the native
materials of the web, and it risks creating a new divide in where business logic lives.

### Why this matters for the bigger decision

For me, one of the key pillars of considering a migration off Ember is to let us
move faster, be more agile, and get rid of the friction of abstractions between the
developer and the web. One thing Ember does very well is its markup: it's still
almost HTML (like ERB), readable and editable even by someone without an OOP background.
If the drive to adopt Phlex or ViewComponents as the default rendering pipeline is
to enforce typing on HTML markup, I find that a very steep price to pay.

Rendering a CRUD interface should be easy and obvious — not an architectural
expedition on the front end. The vanilla version is 67 lines you can read in one
sitting. I'd much rather solve that one extra-tricky view when we get there than
commit to wrapping every HTML tag in a complex and rigid OOP structure.
