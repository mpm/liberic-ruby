require 'spec_helper'
require 'liberic/sdk/configuration'
require 'liberic/config'

module Liberic
  describe Config do
    let(:config) { Config.allocate }

    around do |example|
      original_encoding = Encoding.default_external
      Encoding.default_external = Encoding::UTF_8
      example.run
    ensure
      Encoding.default_external = original_encoding
    end

    describe '#convert_to_eric' do
      it 'converts true to "ja"' do
        expect(config.send(:convert_to_eric, true)).to eq('ja')
      end

      it 'converts false to "nein"' do
        expect(config.send(:convert_to_eric, false)).to eq('nein')
      end

      it 'converts integers to strings' do
        expect(config.send(:convert_to_eric, 1)).to eq('1')
      end

      it 'converts strings to iso-8859-15' do
        expect(config.send(:convert_to_eric, 'äöüß')).to eq('äöüß'.encode('iso-8859-15'))
      end
    end

    describe '#convert_to_ruby' do
      ['yes', 'ja'].each do |input|
        it "converts #{input} to true" do
          expect(config.send(:convert_to_ruby, input)).to eq(true)
        end
      end

      ['no', 'nein'].each do |input|
        it "converts #{input} to false" do
          expect(config.send(:convert_to_ruby, input)).to be(false)
        end
      end

      it 'converts strings to integers' do
        expect(config.send(:convert_to_ruby, '1')).to eq(1)
      end

      it 'converts strings from iso-8859-15 to source encoding' do
        expect(config.send(:convert_to_ruby, 'äöüß'.encode('iso-8859-15'))).to eq('äöüß')
      end
    end
  end
end

RSpec.describe Liberic::Config do
  let(:config) { described_class.allocate }

  {
    eric_home: /Liberic\.eric_home/,
    log_path: /Liberic\.boot!/,
    data_path: /:filename/,
    online: /network/
  }.each do |accessor, hint|
    it "raises a clear error for the removed setting #{accessor}" do
      expect { config.public_send(accessor) }
        .to raise_error(Liberic::Config::UnsupportedSettingError, hint)
      expect { config.public_send("#{accessor}=", "x") }
        .to raise_error(Liberic::Helpers::Invocation::Error, hint)
    end
  end
end
