import { useEffect, useState } from 'react';
import {
  Alert,
  App,
  Button,
  Form,
  Input,
  InputNumber,
  Modal,
  Popconfirm,
  Select,
  Space,
  Table,
  Tag,
  Typography,
  Upload,
} from 'antd';
import { UploadOutlined } from '@ant-design/icons';
import {
  api,
  type Release,
  type ReleaseChannel,
  type ReleaseInput,
  type ReleaseStatus,
} from '../api';

const STATUS_LABELS: Record<ReleaseStatus, string> = {
  draft: '草稿',
  published: '已发布',
  withdrawn: '已撤回',
};
const STATUS_COLORS: Record<ReleaseStatus, string> = {
  draft: 'default',
  published: 'green',
  withdrawn: 'red',
};
const CHANNEL_LABELS: Record<ReleaseChannel, string> = {
  stable: 'Stable',
  beta: 'Beta',
};

type UrlFormValues = ReleaseInput;

function formatSize(bytes: number): string {
  if (!bytes) return '-';
  return `${(bytes / 1024 / 1024).toFixed(2)} MiB`;
}

export default function Releases() {
  const { message } = App.useApp();
  const [rows, setRows] = useState<Release[]>([]);
  const [loading, setLoading] = useState(false);
  const [urlOpen, setUrlOpen] = useState(false);
  const [uploadOpen, setUploadOpen] = useState(false);
  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<Release | null>(null);
  const [uploadFile, setUploadFile] = useState<File | null>(null);
  const [uploading, setUploading] = useState(false);
  const [form] = Form.useForm<UrlFormValues>();
  const [uploadForm] = Form.useForm<{
    channel: ReleaseChannel;
    changelog: string;
    min_version_code: number;
  }>();
  const [editForm] = Form.useForm<Partial<ReleaseInput>>();

  const load = async () => {
    setLoading(true);
    try {
      setRows(await api.releases.list());
    } catch (reason) {
      message.error((reason as Error).message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const openUrlCreate = () => {
    form.setFieldsValue({
      version_name: '',
      version_code: 2004,
      channel: 'stable',
      changelog: '',
      apk_url: '',
      apk_size: 0,
      sha256: '',
      abi: 'arm64-v8a',
      min_version_code: 0,
      package_name: 'community.lmwiki.lmwiki_app',
      min_sdk: 24,
      storage_name: null,
    });
    setUrlOpen(true);
  };

  const submitUrl = async () => {
    const values = await form.validateFields();
    const body: ReleaseInput = {
      ...values,
      storage_name: null,
      package_name: values.package_name || null,
      min_sdk: values.min_sdk ?? null,
    };
    try {
      await api.releases.create(body);
      message.success('版本草稿已创建');
      setUrlOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  const openUpload = () => {
    setUploadFile(null);
    uploadForm.setFieldsValue({
      channel: 'stable',
      changelog: '',
      min_version_code: 0,
    });
    setUploadOpen(true);
  };

  const submitUpload = async () => {
    const values = await uploadForm.validateFields();
    if (!uploadFile) {
      message.warning('请选择 APK 文件');
      return;
    }
    setUploading(true);
    try {
      const created = await api.releases.upload(uploadFile, values);
      message.success(
        `已读取 APK：${created.version_name}（${created.version_code}），已保存为草稿`,
      );
      setUploadOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    } finally {
      setUploading(false);
    }
  };

  const openEdit = (row: Release) => {
    setEditing(row);
    editForm.setFieldsValue({
      version_name: row.version_name,
      version_code: row.version_code,
      channel: row.channel,
      changelog: row.changelog,
      apk_url: row.apk_url,
      apk_size: row.apk_size,
      sha256: row.sha256,
      abi: row.abi,
      min_version_code: row.min_version_code,
      package_name: row.package_name ?? null,
      min_sdk: row.min_sdk ?? null,
    });
    setEditOpen(true);
  };

  const submitEdit = async () => {
    if (!editing) return;
    const values = await editForm.validateFields();
    try {
      if (editing.storage_name) {
        await api.releases.update(editing.id, {
          channel: values.channel,
          changelog: values.changelog,
          min_version_code: values.min_version_code,
        });
      } else {
        await api.releases.update(editing.id, values);
      }
      message.success('草稿已更新');
      setEditOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  const publish = async (row: Release) => {
    try {
      await api.releases.publish(row.id);
      message.success(`已发布 ${row.version_name}（${row.version_code}），清单已签名`);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  const withdraw = async (row: Release) => {
    try {
      await api.releases.withdraw(row.id);
      message.success('已撤回，客户端不再收到该版本');
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  return (
    <>
      <Alert
        type="info"
        showIcon
        style={{ marginBottom: 16 }}
        message="发布说明"
        description="上传 APK 会自动读取包名、versionCode、versionName、minSdk、ABI 并计算大小与 SHA-256。发布时服务端使用独立 Ed25519 私钥签名清单；撤回后公开接口不再返回该版本。"
      />
      <Space style={{ marginBottom: 16 }}>
        <Button type="primary" onClick={openUpload}>
          上传 APK 新建版本
        </Button>
        <Button onClick={openUrlCreate}>配置下载地址新建版本</Button>
        <Button onClick={() => void load()}>刷新</Button>
      </Space>
      <Table
        rowKey="id"
        loading={loading}
        dataSource={rows}
        pagination={false}
        columns={[
          {
            title: '版本',
            width: 150,
            render: (_, row) => (
              <Space direction="vertical" size={0}>
                <span>{row.version_name}</span>
                <Typography.Text type="secondary" className="mono">
                  {row.version_code}
                </Typography.Text>
              </Space>
            ),
          },
          {
            title: '渠道',
            dataIndex: 'channel',
            width: 80,
            render: (value: ReleaseChannel) => CHANNEL_LABELS[value] ?? value,
          },
          {
            title: '状态',
            dataIndex: 'status',
            width: 90,
            render: (value: ReleaseStatus) => (
              <Tag color={STATUS_COLORS[value]}>{STATUS_LABELS[value] ?? value}</Tag>
            ),
          },
          { title: 'ABI', dataIndex: 'abi', width: 100 },
          {
            title: '大小',
            dataIndex: 'apk_size',
            width: 100,
            render: (value: number) => formatSize(value),
          },
          {
            title: '最低版本',
            dataIndex: 'min_version_code',
            width: 90,
          },
          {
            title: 'APK / 校验',
            ellipsis: true,
            render: (_, row) => (
              <Space direction="vertical" size={0}>
                <Typography.Text ellipsis style={{ maxWidth: 260 }}>
                  {row.apk_url}
                </Typography.Text>
                <Typography.Text type="secondary" className="mono">
                  {row.sha256.slice(0, 16)}… · {row.package_name || '-'}
                </Typography.Text>
              </Space>
            ),
          },
          {
            title: '发布时间',
            dataIndex: 'published_at',
            width: 170,
            render: (value?: string | null) => value || '-',
          },
          {
            title: '操作',
            width: 200,
            render: (_, row) => (
              <Space wrap>
                {row.status === 'draft' && (
                  <>
                    <Button size="small" onClick={() => openEdit(row)}>
                      编辑
                    </Button>
                    <Popconfirm
                      title="发布这个版本？发布后会签名并对外可见。"
                      onConfirm={() => void publish(row)}
                    >
                      <Button size="small" type="primary">
                        发布
                      </Button>
                    </Popconfirm>
                    <Popconfirm
                      title="删除这个草稿？"
                      onConfirm={async () => {
                        try {
                          await api.releases.remove(row.id);
                          await load();
                        } catch (reason) {
                          message.error((reason as Error).message);
                        }
                      }}
                    >
                      <Button size="small" danger>
                        删除
                      </Button>
                    </Popconfirm>
                  </>
                )}
                {row.status === 'published' && (
                  <Popconfirm
                    title="撤回这个版本？客户端将不再收到该更新。"
                    onConfirm={() => void withdraw(row)}
                  >
                    <Button size="small" danger>
                      撤回
                    </Button>
                  </Popconfirm>
                )}
              </Space>
            ),
          },
        ]}
      />

      <Modal
        title="配置下载地址新建版本"
        open={urlOpen}
        width={640}
        onCancel={() => setUrlOpen(false)}
        onOk={() => void submitUrl()}
        destroyOnClose
      >
        <Form form={form} layout="vertical">
          <Space size="middle">
            <Form.Item
              name="version_name"
              label="versionName"
              rules={[{ required: true }]}
            >
              <Input placeholder="0.1.1" />
            </Form.Item>
            <Form.Item
              name="version_code"
              label="versionCode"
              rules={[{ required: true }]}
            >
              <InputNumber min={1} />
            </Form.Item>
            <Form.Item name="channel" label="渠道" rules={[{ required: true }]}>
              <Select
                style={{ width: 110 }}
                options={[
                  { value: 'stable', label: 'Stable' },
                  { value: 'beta', label: 'Beta' },
                ]}
              />
            </Form.Item>
          </Space>
          <Form.Item name="abi" label="CPU ABI" rules={[{ required: true }]}>
            <Input placeholder="arm64-v8a" />
          </Form.Item>
          <Form.Item
            name="apk_url"
            label="APK 下载地址（HTTPS）"
            rules={[{ required: true, pattern: /^https:\/\// }]}
          >
            <Input placeholder="https://lmwiki.lz-s.cn/downloads/xxx.apk" />
          </Form.Item>
          <Space size="middle">
            <Form.Item
              name="apk_size"
              label="APK 文件大小（字节）"
              rules={[{ required: true }]}
            >
              <InputNumber min={1} style={{ width: 190 }} />
            </Form.Item>
            <Form.Item
              name="sha256"
              label="SHA-256"
              rules={[{ required: true, pattern: /^[0-9a-f]{64}$/ }]}
            >
              <Input className="mono" style={{ width: 340 }} />
            </Form.Item>
          </Space>
          <Space size="middle">
            <Form.Item name="min_version_code" label="最低兼容 versionCode">
              <InputNumber min={0} />
            </Form.Item>
            <Form.Item name="package_name" label="包名（可空）">
              <Input className="mono" style={{ width: 260 }} />
            </Form.Item>
            <Form.Item name="min_sdk" label="minSdk（可空）">
              <InputNumber min={1} />
            </Form.Item>
          </Space>
          <Form.Item name="changelog" label="更新日志（Markdown）">
            <Input.TextArea rows={6} maxLength={8000} />
          </Form.Item>
        </Form>
      </Modal>

      <Modal
        title="上传 APK 新建版本"
        open={uploadOpen}
        width={560}
        onCancel={() => setUploadOpen(false)}
        onOk={() => void submitUpload()}
        confirmLoading={uploading}
        okText="上传并创建草稿"
        destroyOnClose
      >
        <Form form={uploadForm} layout="vertical">
          <Form.Item label="APK 文件（必选）">
            <Upload
              accept=".apk"
              maxCount={1}
              beforeUpload={(file) => {
                setUploadFile(file);
                return false;
              }}
              onRemove={() => setUploadFile(null)}
            >
              <Button icon={<UploadOutlined />}>选择 APK</Button>
            </Upload>
            <Typography.Text type="secondary">
              元数据（versionCode、versionName、包名、minSdk、ABI、大小、SHA-256）由服务端自动读取。
            </Typography.Text>
          </Form.Item>
          <Form.Item name="channel" label="发布渠道" rules={[{ required: true }]}>
            <Select
              options={[
                { value: 'stable', label: 'Stable' },
                { value: 'beta', label: 'Beta' },
              ]}
            />
          </Form.Item>
          <Form.Item name="min_version_code" label="最低兼容 versionCode">
            <InputNumber min={0} />
          </Form.Item>
          <Form.Item name="changelog" label="更新日志（Markdown）">
            <Input.TextArea rows={6} maxLength={8000} />
          </Form.Item>
        </Form>
      </Modal>

      <Modal
        title="编辑版本草稿"
        open={editOpen}
        width={640}
        onCancel={() => setEditOpen(false)}
        onOk={() => void submitEdit()}
        destroyOnClose
      >
        <Form form={editForm} layout="vertical">
          <Space size="middle">
            <Form.Item name="version_name" label="versionName">
              <Input disabled={!!editing?.storage_name} />
            </Form.Item>
            <Form.Item name="version_code" label="versionCode">
              <InputNumber min={1} disabled={!!editing?.storage_name} />
            </Form.Item>
            <Form.Item name="channel" label="渠道">
              <Select
                style={{ width: 110 }}
                options={[
                  { value: 'stable', label: 'Stable' },
                  { value: 'beta', label: 'Beta' },
                ]}
              />
            </Form.Item>
          </Space>
          <Form.Item name="abi" label="CPU ABI">
            <Input disabled={!!editing?.storage_name} />
          </Form.Item>
          {!editing?.storage_name && (
            <>
              <Form.Item name="apk_url" label="APK 下载地址（HTTPS）">
                <Input />
              </Form.Item>
              <Space size="middle">
                <Form.Item name="apk_size" label="APK 大小（字节）">
                  <InputNumber min={1} />
                </Form.Item>
                <Form.Item name="sha256" label="SHA-256">
                  <Input className="mono" />
                </Form.Item>
              </Space>
            </>
          )}
          {editing?.storage_name && (
            <Alert
              style={{ marginBottom: 16 }}
              type="success"
              message={`已绑定上传文件 ${editing.storage_name}`}
              description={`服务端解析：${editing.package_name || '-'} · minSdk ${editing.min_sdk ?? '-'} · SHA-256 ${editing.sha256}`}
            />
          )}
          <Form.Item name="min_version_code" label="最低兼容 versionCode">
            <InputNumber min={0} />
          </Form.Item>
          <Form.Item name="changelog" label="更新日志（Markdown）">
            <Input.TextArea rows={6} maxLength={8000} />
          </Form.Item>
        </Form>
      </Modal>
    </>
  );
}
