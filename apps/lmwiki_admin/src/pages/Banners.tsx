import { useEffect, useState } from 'react';
import {
  App,
  Button,
  Form,
  Input,
  InputNumber,
  Modal,
  Popconfirm,
  Select,
  Space,
  Switch,
  Table,
} from 'antd';
import { api, type Banner } from '../api';

type FormValues = Omit<Banner, 'id'>;

const TARGET_LABELS: Record<Banner['target_type'], string> = {
  article: 'App 内词条',
  forum: '论坛主题',
  notice: '通告',
  external: '外部链接',
};

function formatTime(value?: string | null): string {
  if (!value) return '';
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return value;
  return parsed.toLocaleString('zh-CN', { hour12: false });
}

export default function Banners() {
  const { message } = App.useApp();
  const [rows, setRows] = useState<Banner[]>([]);
  const [loading, setLoading] = useState(false);
  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Banner | null>(null);
  const [form] = Form.useForm<FormValues>();

  const load = async () => {
    setLoading(true);
    try {
      setRows(await api.banners.list());
    } catch (reason) {
      message.error((reason as Error).message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const openCreate = () => {
    setEditing(null);
    form.setFieldsValue({
      title: '',
      image_url: '',
      target_type: 'article',
      target: '',
      sort: 0,
      enabled: true,
      starts_at: null,
      ends_at: null,
    });
    setOpen(true);
  };

  const openEdit = (row: Banner) => {
    setEditing(row);
    form.setFieldsValue(row);
    setOpen(true);
  };

  const submit = async () => {
    const values = await form.validateFields();
    const body: FormValues = {
      ...values,
      target: values.target || null,
      starts_at: values.starts_at || null,
      ends_at: values.ends_at || null,
    };
    try {
      if (editing) {
        await api.banners.update(editing.id, body);
        message.success('Banner 已更新');
      } else {
        await api.banners.create(body);
        message.success('Banner 已创建');
      }
      setOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  return (
    <>
      <Space style={{ marginBottom: 16 }}>
        <Button type="primary" onClick={openCreate}>
          新建 Banner
        </Button>
        <Button onClick={() => void load()}>刷新</Button>
      </Space>
      <Table
        rowKey="id"
        loading={loading}
        dataSource={rows}
        pagination={false}
        columns={[
          { title: '标题', dataIndex: 'title' },
          {
            title: '跳转',
            dataIndex: 'target_type',
            width: 120,
            render: (value: Banner['target_type']) => TARGET_LABELS[value] ?? value,
          },
          { title: '目标', dataIndex: 'target', ellipsis: true },
          {
            title: '生效期',
            width: 220,
            render: (_, row: Banner) =>
              `${formatTime(row.starts_at) || '立即'} ~ ${formatTime(row.ends_at) || '长期'}`,
          },
          { title: '排序', dataIndex: 'sort', width: 70 },
          {
            title: '启用',
            dataIndex: 'enabled',
            width: 70,
            render: (value: boolean) => (value ? '是' : '否'),
          },
          {
            title: '操作',
            width: 140,
            render: (_, row: Banner) => (
              <Space>
                <Button size="small" onClick={() => openEdit(row)}>
                  编辑
                </Button>
                <Popconfirm
                  title="删除这个 Banner？"
                  onConfirm={async () => {
                    try {
                      await api.banners.remove(row.id);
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
              </Space>
            ),
          },
        ]}
      />
      <Modal
        title={editing ? '编辑 Banner' : '新建 Banner'}
        open={open}
        onCancel={() => setOpen(false)}
        onOk={() => void submit()}
        destroyOnClose
      >
        <Form form={form} layout="vertical">
          <Form.Item name="title" label="标题" rules={[{ required: true }]}>
            <Input maxLength={120} />
          </Form.Item>
          <Form.Item
            name="image_url"
            label="图片地址（HTTPS）"
            extra="建议 16:9 横图（如 1200×630），App 首页以圆角卡片裁切展示。"
            rules={[
              { required: true, message: '请填写图片地址' },
              { pattern: /^https:\/\/\S+$/, message: '只支持 https:// 开头的图片地址' },
            ]}
          >
            <Input placeholder="https://lmwiki.lz-s.cn/og.png" />
          </Form.Item>
          <Form.Item name="target_type" label="跳转类型" rules={[{ required: true }]}>
            <Select
              options={[
                { value: 'article', label: 'App 内词条' },
                { value: 'forum', label: '论坛主题' },
                { value: 'notice', label: '通告' },
                { value: 'external', label: '允许的外部链接' },
              ]}
            />
          </Form.Item>
          <Form.Item
            name="target"
            label="跳转目标"
            extra="词条：slug（如 phigros）；论坛：主题 id（如 18542417）；通告：编号（如 56）；外部链接：https:// 网址。"
            rules={[{ required: true, message: '请填写跳转目标' }]}
          >
            <Input />
          </Form.Item>
          <Form.Item name="sort" label="排序（数字越小越靠前）">
            <InputNumber style={{ width: '100%' }} />
          </Form.Item>
          <Form.Item name="enabled" label="启用" valuePropName="checked">
            <Switch />
          </Form.Item>
          <Form.Item
            name="starts_at"
            label="开始时间（ISO 8601，可空）"
            extra="留空立即生效；不带时区按 UTC 处理。"
          >
            <Input placeholder="2026-12-17T00:00:00+08:00" />
          </Form.Item>
          <Form.Item name="ends_at" label="结束时间（ISO 8601，可空）">
            <Input placeholder="2026-12-24T00:00:00+08:00" />
          </Form.Item>
        </Form>
      </Modal>
    </>
  );
}
