require_relative "lib/feedback/version"

Gem::Specification.new do |spec|
  spec.name    = "feedback"
  spec.version = Feedback::VERSION
  spec.authors = ["Bert Hajee"]
  spec.email   = ["bert.hajee@enterprisemodules.com"]

  spec.summary     = "In-app user feedback that creates GitHub issues."
  spec.description = "A Rails engine that lets authenticated users report errors or suggestions (with an optional auto-captured screenshot) as GitHub issues."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 4.0"

  spec.files = Dir.glob("{app,config,lib}/**/*", File::FNM_DOTMATCH)
                  .reject { |path| File.directory?(path) }
                  .concat(%w[README.md feedback.gemspec])
                  .uniq
  spec.require_paths = ["lib"]

  spec.add_dependency "jwt", ">= 2.0"
  spec.add_dependency "rails", ">= 7.1", "< 9.0"

  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "webmock", "~> 3.20"
end
