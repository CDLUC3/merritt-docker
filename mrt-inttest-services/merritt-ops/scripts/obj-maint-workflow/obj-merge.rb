require 'aws-sdk-s3'
require 'json'
require 'stringio'
require 'csv'

class ObjectAggregator
  def initialize
    @report_bucket = ENV.fetch('S3REPORT_BUCKET', '')
    @cache_bucket = ENV.fetch('S3CACHE_BUCKET', '')
    @stack = ENV.fetch('MERRITT_ECS', 'ecs-dev')
    raise 'S3REPORT_BUCKET environment variable not set' if @report_bucket.empty?
    raise 'S3CACHE_BUCKET environment variable not set' if @cache_bucket.empty?

    @collections = {}
    @s3_client = Aws::S3::Client.new(region: 'us-west-2')
  end

  def workflow_path
    "workflow/#{@stack}/"
  end

  def workflow_path_mnemonic(mnemonic)
    "#{workflow_path}#{mnemonic}/"
  end

  def mnemonic_from_path(path)
    keyarr = path.split('/')
    mnemonic = ''
    mnemonic = keyarr[2] unless keyarr.length < 3
    mnemonic
  end

  def key_from_path(path)
    keyarr = path.split('/')
    keyarr.shift
    keyarr.shift
    keyarr.shift
    key = keyarr.join('/')
    key
  end

  def batch_checkm(mnemonic, key, batcharr)
    buffer = StringIO.new
    buffer << %(#%checkm_0.7
#%profile | http://uc3.cdlib.org/registry/ingest/manifest/mrt-batch-manifest
#%prefix | mrt: | http://merritt.cdlib.org/terms#
#%prefix | nfo: | http://www.semanticdesktop.org/ontologies/2007/03/22/nfo#
#%fields | nfo:fileUrl | nfo:hashAlgorithm | nfo:hashValue | nfo:fileSize | nfo:fileLastModified | nfo:fileName | mrt:primaryIdentifier | mrt:localIdentifier | mrt:creator | mrt:title | mrt:date)
    buffer.puts
    CSV.generate(col_sep: '|', row_sep: "\n", force_quotes: false) do |csv|
      batcharr.each_with_index do |batch, index|
        keyindex = "#{key}-#{index+1}"
        csv << [
          "https://#{@cache_bucket}.s3.us-west-2.amazonaws.com/#{workflow_path_mnemonic(mnemonic)}jobs/#{keyindex}.checkm",
          nil,
          nil,
          nil,
          nil,
          "#{keyindex}.checkm",
          nil,
          batch[:local_id],
          batch[:author],
          batch[:title],
          batch[:date]
        ]          
      end
      buffer.puts csv.string
    end
    buffer.puts %(#%eof)
    buffer.string
  end

  def get_url_json(url)
    uri = URI.parse(url)
    response = Net::HTTP.get_response(uri)
    JSON.parse(response.body)
  rescue StandardError
    {}
  end
    
  def get_producer_files(ark)
    files = []
    url = "http://inventory:8080/inventory/versions/#{CGI.escape(ark)}?t=json"
    resp = get_url_json(url).fetch('invv:versionsState', {})
    nodenum = resp.fetch('invv:node', -1)
    version = resp.fetch('invv:currentVersion', -1)
    url = "http://store:8080/store/ingestlink/#{nodenum}/#{CGI.escape(ark)}/#{version}"
    uri = URI.parse(url)
    response = Net::HTTP.get_response(uri)
    response.body.split("\n").each do |line|
      next if line =~ /^#%/
      next if line =~ /\/store\/manifest\//
      files << line.strip
    end
    files
  rescue StandardError => e
    puts "Error retrieving producer files for ark #{ark}: #{e.message}"
    []
  end

  def object_checkm(files)
    buffer = StringIO.new
    buffer << %(#%checkm_0.7
#%profile | http://uc3.cdlib.org/registry/ingest/manifest/mrt-ingest-manifest
#%prefix | mrt: | http://merritt.cdlib.org/terms#
#%prefix | nfo: | http://www.semanticdesktop.org/ontologies/2007/03/22/nfo#
#%fields | nfo:fileUrl | nfo:hashAlgorithm | nfo:hashValue | nfo:fileSize | nfo:fileLastModified | nfo:fileName | mrt:mimeType)
    buffer.puts
    CSV.generate(col_sep: '|', row_sep: "\n", force_quotes: false) do |csv|
      files.each do |ark|
        get_producer_files(ark).each do |fileline|
          filearr = fileline.split('|')
          csv << [
            filearr[0],
            nil,
            nil,
            nil,
            nil,
            filearr[5],
            nil,
            nil,
            nil,
            nil,
            nil
          ]
        end
      end
      buffer.puts csv.string
    end
    buffer.puts %(#%eof)
    buffer.string
  end

  def load_collections
    @s3_client.list_objects_v2(bucket: @report_bucket, prefix: workflow_path).contents.each do |objpath|
      tags = @s3_client.get_object_tagging(bucket: @report_bucket, key: objpath.key)
        .tag_set.map { |tag| [tag.key, tag.value.to_sym] }.to_h
      next unless tags.fetch('status', :input) == :input

      obj = @s3_client.get_object(bucket: @report_bucket, key: objpath.key)

      mnemonic = mnemonic_from_path(objpath.key)
      key = key_from_path(objpath.key)

      @collections[mnemonic] ||= {}
      @collections[mnemonic][key] = []
      JSON.parse(obj.body.read).each do |rec|
        job = {
          local_id: rec['local-id'],
          title: rec['title'],
          author: rec['author'],
          date: rec['date'],
          files: []
        }
        rec['mrt-arks'].each do |ark|
          ark = ark.start_with?('ark:/') ? ark : "ark:/13030/#{ark}"
          job[:files] << ark
        end
        @collections[mnemonic][key] << job
      end  
    end
  end

  def post_manifests
    skip_upload = false
    @collections.each do |mnemonic, batches|
      batches.each do |key, batcharr|
        batcharr.each_with_index do |batch, index|
          path = "#{workflow_path_mnemonic(mnemonic)}jobs/#{key}-#{index+1}.checkm"
          if skip_upload
            puts " - Path #{path}"
          else
            @s3_client.put_object(
              bucket: @cache_bucket,
              key: path,
              body: object_checkm(batch[:files])
            ) unless skip_upload
          end
        end

        path = "#{workflow_path_mnemonic(mnemonic)}batches/#{key}.checkm"
        body = batch_checkm(mnemonic,key, batcharr)
        puts "Generated s3://#{@cache_bucket}/#{path}"
        if skip_upload
          puts
          puts body
          puts
          puts
        else
          @s3_client.put_object(
            bucket: @cache_bucket,
            key: path,
            body: body
          )
        end
      end
    end  
  end
end

objagg = ObjectAggregator.new
objagg.load_collections
objagg.post_manifests